/**
 * Tests the request page actions and the status model (FR-REQ-004.3, FR-REQ-006.1, FR-REQ-007.1,
 * VR-REQ-004, VR-REQ-005, VR-REQ-007, AC-REQ-003), run as real persona users.
 */
@IsTest
private class MaintenanceRequestActionsTest {
  /** Can create and edit requests, but has no FO360_Request_Approve. */
  private static final String JUNIOR = 'Junior Coordinator';

  @TestSetup
  static void setup() {
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_SERVICE_COORDINATOR);
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_FINANCE_MANAGER);
    FieldOpsTestData.createUserWithPermissionSets(
      JUNIOR,
      new List<String>{ 'FO360_Base', 'FO360_Request_Manage' }
    );
    System.runAs(new User(Id = UserInfo.getUserId())) {
      Account customer = FieldOpsTestData.createCustomerWithPrimary(
        'Al Noor Towers LLC'
      );
      Contact requester = FieldOpsTestData.createRequester(
        customer.Id,
        'Saleh Requester'
      );
      Property__c tower = FieldOpsTestData.createProperty(
        customer.Id,
        'Marina Heights Tower'
      );
      // Owned by the coordinator, so these tests depend on the status model only. Sharing is
      // tested in MaintenanceRequestAccessTest.
      Maintenance_Request__c request = FieldOpsTestData.newRequest(
        tower.Id,
        requester.Id,
        'No cooling on floor 12'
      );
      request.OwnerId = coordinator().Id;
      Database.insert(request, AccessLevel.SYSTEM_MODE);
    }
  }

  private static User userNamed(String lastName) {
    return [
      SELECT Id
      FROM User
      WHERE LastName = :lastName AND IsActive = TRUE
      WITH SYSTEM_MODE
      ORDER BY CreatedDate DESC
      LIMIT 1
    ];
  }

  private static User coordinator() {
    return userNamed(FieldOpsTestData.GROUP_SERVICE_COORDINATOR);
  }

  private static Id requestId() {
    return [SELECT Id FROM Maintenance_Request__c WITH SYSTEM_MODE LIMIT 1].Id;
  }

  private static Maintenance_Request__c reload() {
    return [
      SELECT Status__c, Reason__c, Reason_Comment__c
      FROM Maintenance_Request__c
      WHERE Id = :requestId()
      WITH SYSTEM_MODE
    ];
  }

  private static List<String> actionNames() {
    List<String> names = new List<String>();
    for (
      MaintenanceRequestActions.Action action : MaintenanceRequestActions.getActions(
          requestId()
        )
        .actions
    ) {
      names.add(action.name);
    }
    return names;
  }

  /** Runs the action and returns the error message, or '' when it worked. */
  private static String run(String action, String reason, String comment) {
    try {
      MaintenanceRequestActions.run(requestId(), action, reason, comment);
      return '';
    } catch (AuraHandledException e) {
      return e.getMessage();
    }
  }

  /** Puts the request in a status by following the status model, as the coordinator. */
  private static void moveTo(List<String> actions) {
    System.runAs(coordinator()) {
      for (String action : actions) {
        Assert.areEqual('', run(action, null, null), action);
      }
    }
  }

  @IsTest
  static void newRequestOffersReviewInformationRejectAndCancel() {
    System.runAs(coordinator()) {
      MaintenanceRequestActions.Available available = MaintenanceRequestActions.getActions(
        requestId()
      );
      Assert.areEqual(
        new List<String>{
          'start_review',
          'request_information',
          'reject',
          'cancel'
        },
        actionNames(),
        'FR-REQ-006.1'
      );
      Assert.areEqual(6, available.reasons.size(), 'FR-REQ-007.1 reasons');
    }
  }

  @IsTest
  static void coordinatorReviewsAndApproves() {
    System.runAs(coordinator()) {
      Assert.areEqual('', run('start_review', null, null));
      Assert.areEqual('Under Review', reload().Status__c);
      Assert.isTrue(actionNames().contains('approve'));

      Assert.areEqual('', run('approve', null, null));
      Assert.areEqual('Approved', reload().Status__c, 'FR-REQ-006');
      Assert.areEqual(new List<String>{ 'cancel' }, actionNames());
    }
  }

  @IsTest
  static void requestInformationThenResumeReview() {
    moveTo(new List<String>{ 'start_review', 'request_information' });
    Assert.areEqual('Pending Information', reload().Status__c);

    System.runAs(coordinator()) {
      Assert.areEqual(
        new List<String>{ 'resume_review', 'cancel' },
        actionNames()
      );
      Assert.areEqual('', run('resume_review', null, null));
    }
    Assert.areEqual('Under Review', reload().Status__c, 'FR-REQ-006.3');
  }

  @IsTest
  static void rejectingWithoutAReasonIsBlocked() {
    System.runAs(coordinator()) {
      Assert.areEqual(
        'A reason is required. Choose why the request is being rejected or cancelled.',
        run('reject', null, null),
        'VR-REQ-004, AC-REQ-003'
      );
    }
    Assert.areEqual('New', reload().Status__c);
  }

  @IsTest
  static void otherReasonNeedsAComment() {
    System.runAs(coordinator()) {
      Assert.areEqual(
        'Describe the reason in the comment.',
        run('reject', 'Other', ' '),
        'VR-REQ-005'
      );
    }
  }

  @IsTest
  static void rejectedRequestKeepsItsReasonAndIsFinal() {
    System.runAs(coordinator()) {
      Assert.areEqual('', run('reject', 'Duplicate', 'Same as REQ-000001'));
      Assert.isTrue(actionNames().isEmpty(), 'Rejected is final');

      Database.SaveResult result = Database.update(
        new Maintenance_Request__c(Id = requestId(), Subject__c = 'Changed'),
        false,
        AccessLevel.USER_MODE
      );
      Assert.areEqual(
        'This request is closed and can\'t be changed.',
        result.getErrors()[0].getMessage(),
        'VR-REQ-007'
      );
    }
    Maintenance_Request__c saved = reload();
    Assert.areEqual('Rejected', saved.Status__c);
    Assert.areEqual('Duplicate', saved.Reason__c, 'FR-REQ-007.1');
    Assert.areEqual('Same as REQ-000001', saved.Reason_Comment__c);
  }

  @IsTest
  static void approvedRequestCanBeCancelled() {
    moveTo(new List<String>{ 'start_review', 'approve' });

    System.runAs(coordinator()) {
      Assert.areEqual('', run('cancel', 'Withdrawn by customer', null));
    }
    Assert.areEqual('Cancelled', reload().Status__c);
  }

  @IsTest
  static void actionsNotAllowedForTheStatusAreRefused() {
    System.runAs(coordinator()) {
      Assert.areEqual(
        'This action isn\'t available for this request. Refresh the page and try again.',
        run('approve', null, null),
        'Approve needs Under Review'
      );
      Assert.areEqual(
        'This action isn\'t available for this request. Refresh the page and try again.',
        run('no_such_action', null, null)
      );
    }
  }

  @IsTest
  static void userWithoutApprovePermissionReviewsButCannotApproveOrReject() {
    moveTo(new List<String>{ 'start_review' });
    // The junior user has no FieldOps role, so they reach only requests they own: give them this one.
    Database.update(
      new Maintenance_Request__c(
        Id = requestId(),
        OwnerId = userNamed(JUNIOR).Id
      ),
      AccessLevel.SYSTEM_MODE
    );

    System.runAs(userNamed(JUNIOR)) {
      Assert.areEqual(
        new List<String>{ 'request_information' },
        actionNames(),
        'PC-REQ-006'
      );
      Assert.areNotEqual('', run('approve', null, null));
    }
    Assert.areEqual('Under Review', reload().Status__c);
  }

  @IsTest
  static void statusChangesOutsideTheModelAreBlocked() {
    Database.SaveResult result = Database.update(
      new Maintenance_Request__c(Id = requestId(), Status__c = 'Approved'),
      false,
      AccessLevel.SYSTEM_MODE
    );

    Assert.areEqual(
      'A request can\'t move from New to Approved.',
      result.getErrors()[0].getMessage(),
      'REQ status model'
    );
  }

  @IsTest
  static void approvingNeedsThePermissionEvenOutsideTheButtons() {
    moveTo(new List<String>{ 'start_review' });
    Id targetId = requestId();
    Database.update(
      new Maintenance_Request__c(Id = targetId, OwnerId = userNamed(JUNIOR).Id),
      AccessLevel.SYSTEM_MODE
    );
    Database.SaveResult result;
    System.runAs(userNamed(JUNIOR)) {
      // System mode, as an integration would: Status is read-only, so only the trigger can stop it.
      result = Database.update(
        new Maintenance_Request__c(Id = targetId, Status__c = 'Approved'),
        false,
        AccessLevel.SYSTEM_MODE
      );
    }

    Assert.areEqual(
      'Only coordinators and managers can approve, reject or cancel a request.',
      result.getErrors()[0].getMessage(),
      'FR-REQ-006'
    );
  }

  @IsTest
  static void priorityChangeAfterApprovalNeedsAReason() {
    moveTo(new List<String>{ 'start_review', 'approve' });

    System.runAs(coordinator()) {
      Database.SaveResult withoutReason = Database.update(
        new Maintenance_Request__c(Id = requestId(), Priority__c = 'High'),
        false,
        AccessLevel.USER_MODE
      );
      Assert.areEqual(
        'Give a reason for changing the priority of an approved request.',
        withoutReason.getErrors()[0].getMessage(),
        'FR-REQ-004.3'
      );

      Database.SaveResult withReason = Database.update(
        new Maintenance_Request__c(
          Id = requestId(),
          Priority__c = 'High',
          Priority_Change_Reason__c = 'Second unit failed'
        ),
        false,
        AccessLevel.USER_MODE
      );
      Assert.isTrue(withReason.isSuccess(), 'FR-REQ-004.3');
    }
  }

  @IsTest
  static void readersGetNoActions() {
    System.runAs(userNamed(FieldOpsTestData.GROUP_FINANCE_MANAGER)) {
      Assert.isTrue(actionNames().isEmpty(), 'Finance reads only');
      Assert.areNotEqual('', run('start_review', null, null));
    }
    Assert.areEqual('New', reload().Status__c);
  }
}
