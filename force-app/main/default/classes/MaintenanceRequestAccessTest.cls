/**
 * Record and object access to maintenance requests, run as real users of each persona
 * (FO360-SEC-001: object access, Private sharing, SR-001, SR-004, View All, SP-005, field access).
 */
@IsTest
private class MaintenanceRequestAccessTest {
  @TestSetup
  static void setup() {
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_OPERATIONS_MANAGER);
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_SERVICE_COORDINATOR);
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_FIELD_TECHNICIAN);
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_VENDOR_MANAGER);
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_FINANCE_MANAGER);
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_SYSTEM_ADMINISTRATOR);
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
      // Logged by someone else, so access comes from sharing, not ownership.
      FieldOpsTestData.createRequest(
        tower.Id,
        requester.Id,
        'No cooling on floor 12'
      );
    }
  }

  private static User userOf(String accessGroup) {
    return [
      SELECT Id
      FROM User
      WHERE LastName = :accessGroup AND IsActive = TRUE
      WITH SYSTEM_MODE
      ORDER BY CreatedDate DESC
      LIMIT 1
    ];
  }

  private static Integer visibleRequests() {
    return [SELECT COUNT() FROM Maintenance_Request__c WITH USER_MODE];
  }

  @IsTest
  static void coordinatorLogsACriticalRequestAndOwnsIt() {
    Property__c tower = [
      SELECT Id
      FROM Property__c
      WITH SYSTEM_MODE
      LIMIT 1
    ];
    Contact requester = [
      SELECT Id
      FROM Contact
      WHERE LastName = 'Saleh Requester'
      WITH SYSTEM_MODE
    ];
    User coordinator = userOf(FieldOpsTestData.GROUP_SERVICE_COORDINATOR);
    Maintenance_Request__c request = FieldOpsTestData.newRequest(
      tower.Id,
      requester.Id,
      'Lift stuck between floors'
    );
    request.Priority__c = 'Critical';

    System.runAs(coordinator) {
      Database.insert(request, AccessLevel.USER_MODE);
    }

    Maintenance_Request__c saved = [
      SELECT OwnerId, Priority__c
      FROM Maintenance_Request__c
      WHERE Id = :request.Id
      WITH SYSTEM_MODE
    ];
    Assert.areEqual(coordinator.Id, saved.OwnerId, 'Ownership: who logged it');
    Assert.areEqual('Critical', saved.Priority__c, 'FR-REQ-004.2');
  }

  @IsTest
  static void coordinatorEditsRequestsLoggedByOthers() {
    System.runAs(userOf(FieldOpsTestData.GROUP_SERVICE_COORDINATOR)) {
      Maintenance_Request__c request = [
        SELECT Id
        FROM Maintenance_Request__c
        WITH USER_MODE
      ];
      request.Priority__c = 'High';
      Database.SaveResult result = Database.update(
        request,
        false,
        AccessLevel.USER_MODE
      );
      Assert.isTrue(result.isSuccess(), 'SR-001: ' + result.getErrors());
    }
  }

  @IsTest
  static void operationsManagerSeesEveryRequest() {
    System.runAs(userOf(FieldOpsTestData.GROUP_OPERATIONS_MANAGER)) {
      Assert.areEqual(
        1,
        visibleRequests(),
        'View All (FO360_Operations_View_All)'
      );
    }
  }

  @IsTest
  static void financeReadsEveryRequestButCannotChangeThem() {
    System.runAs(userOf(FieldOpsTestData.GROUP_FINANCE_MANAGER)) {
      Assert.areEqual(1, visibleRequests(), 'SR-004');
      Assert.isFalse(Schema.SObjectType.Maintenance_Request__c.isCreateable());
      Assert.isFalse(Schema.SObjectType.Maintenance_Request__c.isUpdateable());
    }
  }

  @IsTest
  static void technicianSeesNoRequestUntilAssigned() {
    System.runAs(userOf(FieldOpsTestData.GROUP_FIELD_TECHNICIAN)) {
      Assert.isTrue(Schema.SObjectType.Maintenance_Request__c.isAccessible());
      Assert.areEqual(0, visibleRequests(), 'SP-004: only assigned jobs');
    }
  }

  @IsTest
  static void vendorManagerHasNoAccessToRequests() {
    System.runAs(userOf(FieldOpsTestData.GROUP_VENDOR_MANAGER)) {
      Assert.isFalse(
        Schema.SObjectType.Maintenance_Request__c.isAccessible(),
        'Object access: Vendor Manager —'
      );
    }
  }

  @IsTest
  static void managersAndCoordinatorsHaveNoDelete() {
    for (
      String accessGroup : new List<String>{
        FieldOpsTestData.GROUP_OPERATIONS_MANAGER,
        FieldOpsTestData.GROUP_SERVICE_COORDINATOR
      }
    ) {
      Assert.isFalse(canDelete(accessGroup), 'SP-005: ' + accessGroup);
    }
  }

  private static Boolean canDelete(String accessGroup) {
    Boolean deletable;
    System.runAs(userOf(accessGroup)) {
      deletable = Schema.SObjectType.Maintenance_Request__c.isDeletable();
    }
    return deletable;
  }

  @IsTest
  static void evenAdministratorsCannotDeleteRequests() {
    Database.DeleteResult result;
    System.runAs(userOf(FieldOpsTestData.GROUP_SYSTEM_ADMINISTRATOR)) {
      Maintenance_Request__c request = [
        SELECT Id
        FROM Maintenance_Request__c
        WITH USER_MODE
        LIMIT 1
      ];
      result = Database.delete(request, false, AccessLevel.USER_MODE);
    }

    Assert.areEqual(
      'Maintenance requests can\'t be deleted. Cancel the request instead.',
      result.getErrors()[0].getMessage(),
      'SP-005'
    );
  }

  @IsTest
  static void statusAndCustomerAreReadOnlyForEveryone() {
    for (
      String accessGroup : new List<String>{
        FieldOpsTestData.GROUP_SERVICE_COORDINATOR,
        FieldOpsTestData.GROUP_SYSTEM_ADMINISTRATOR
      }
    ) {
      System.runAs(userOf(accessGroup)) {
        Map<String, Schema.SObjectField> fields = Schema.SObjectType.Maintenance_Request__c.fields.getMap();
        for (
          String systemField : new List<String>{ 'Status__c', 'Customer__c' }
        ) {
          Assert.isFalse(
            fields.get(systemField).getDescribe().isUpdateable(),
            accessGroup + ': ' + systemField + ' is set by the system'
          );
        }
      }
    }
  }
}
