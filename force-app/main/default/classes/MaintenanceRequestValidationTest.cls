/**
 * Tests the request validation rules that do not need a status change
 * (VR-REQ-001 to VR-REQ-003, VR-REQ-008, VR-REQ-009, VR-AST-004, FR-REQ-004.2, AC-REQ-006).
 */
@IsTest
private class MaintenanceRequestValidationTest {
  /** Can create and edit requests, but has no FO360_Request_Approve. */
  private static final String JUNIOR = 'Junior Coordinator';

  @TestSetup
  static void setup() {
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_OPERATIONS_MANAGER);
    FieldOpsTestData.createUserWithPermissionSets(
      JUNIOR,
      new List<String>{ 'FO360_Base', 'FO360_Request_Manage' }
    );
    System.runAs(new User(Id = UserInfo.getUserId())) {
      Account customer = FieldOpsTestData.createCustomerWithPrimary(
        'Al Noor Towers LLC'
      );
      FieldOpsTestData.createRequester(customer.Id, 'Saleh Requester');
      Property__c tower = FieldOpsTestData.createProperty(
        customer.Id,
        'Marina Heights Tower'
      );
      FieldOpsTestData.createEquipment(tower.Id, 'Chiller 1');
      Property__c annex = FieldOpsTestData.createProperty(
        customer.Id,
        'Marina Annex'
      );
      FieldOpsTestData.createLocation(annex.Id, 'Basement', null);
      FieldOpsTestData.createEquipment(annex.Id, 'Pump 1');

      Account other = FieldOpsTestData.createCustomerWithPrimary(
        'Gulf Horizon Hotels'
      );
      FieldOpsTestData.createRequester(other.Id, 'Other Requester');
    }
  }

  private static Id propertyId(String name) {
    return [SELECT Id FROM Property__c WHERE Name = :name WITH SYSTEM_MODE].Id;
  }

  private static Id contactId(String lastName) {
    return [
      SELECT Id
      FROM Contact
      WHERE LastName = :lastName
      WITH SYSTEM_MODE
    ]
    .Id;
  }

  private static Id assetId(String name) {
    return [SELECT Id FROM Equipment__c WHERE Name = :name WITH SYSTEM_MODE].Id;
  }

  private static Maintenance_Request__c newRequest() {
    return FieldOpsTestData.newRequest(
      propertyId('Marina Heights Tower'),
      contactId('Saleh Requester'),
      'No cooling on floor 12'
    );
  }

  /** The first error message of the insert, or '' when it succeeded. */
  private static String insertError(Maintenance_Request__c request) {
    Database.SaveResult result = Database.insert(
      request,
      false,
      AccessLevel.SYSTEM_MODE
    );
    return result.isSuccess() ? '' : result.getErrors()[0].getMessage();
  }

  @IsTest
  static void validRequestIsSaved() {
    Assert.areEqual('', insertError(newRequest()), 'AC-REQ-001');
  }

  @IsTest
  static void propertyMustBeActive() {
    Property__c tower = new Property__c(
      Id = propertyId('Marina Heights Tower'),
      Status__c = 'Inactive'
    );
    Database.update(tower, AccessLevel.SYSTEM_MODE);

    Assert.areEqual(
      'Choose an active property of an active customer.',
      insertError(newRequest()),
      'VR-REQ-001'
    );
  }

  @IsTest
  static void customerMustBeActive() {
    Account customer = [
      SELECT Id
      FROM Account
      WHERE Name = 'Al Noor Towers LLC'
      WITH SYSTEM_MODE
    ];
    customer.Customer_Status__c = 'On Hold';
    Database.update(customer, AccessLevel.SYSTEM_MODE);

    Assert.areEqual(
      'Choose an active property of an active customer.',
      insertError(newRequest()),
      'VR-REQ-001, FR-CUS-005.2'
    );
  }

  @IsTest
  static void requestNeedsAPropertyOrAnAsset() {
    Maintenance_Request__c request = newRequest();
    request.Property__c = null;

    Assert.areEqual(
      'Choose an active property of an active customer.',
      insertError(request),
      'VR-REQ-001'
    );
  }

  @IsTest
  static void requesterMustBeAnAuthorisedRequester() {
    Maintenance_Request__c request = newRequest();
    request.Requester__c = contactId('Al Noor Towers LLC Primary');

    Assert.areEqual(
      'This contact isn\'t authorised to raise requests for this customer.',
      insertError(request),
      'VR-REQ-002, AC-REQ-006'
    );
  }

  @IsTest
  static void requesterMustBelongToTheCustomer() {
    Maintenance_Request__c request = newRequest();
    request.Requester__c = contactId('Other Requester');

    Assert.areEqual(
      'This contact isn\'t authorised to raise requests for this customer.',
      insertError(request),
      'VR-REQ-002'
    );
  }

  @IsTest
  static void categoryAndPriorityAreRequired() {
    Maintenance_Request__c request = newRequest();
    request.Category__c = null;

    Assert.areEqual(
      'Choose a category and a priority.',
      insertError(request),
      'VR-REQ-003'
    );
  }

  @IsTest
  static void descriptionIsRequired() {
    Maintenance_Request__c request = newRequest();
    request.Description__c = null;

    Assert.areEqual(
      'Describe the problem the customer reported.',
      insertError(request),
      'FR-REQ-001.1'
    );
  }

  @IsTest
  static void assetMustBeInTheProperty() {
    Maintenance_Request__c request = newRequest();
    request.Equipment__c = assetId('Pump 1');

    Assert.areEqual(
      'The asset and location must be in the selected property.',
      insertError(request),
      'VR-REQ-008'
    );
  }

  @IsTest
  static void locationMustBeInTheProperty() {
    Maintenance_Request__c request = newRequest();
    request.Service_Location__c = [
      SELECT Id
      FROM Service_Location__c
      WHERE Name = 'Basement'
      WITH SYSTEM_MODE
    ]
    .Id;

    Assert.areEqual(
      'The asset and location must be in the selected property.',
      insertError(request),
      'VR-REQ-008'
    );
  }

  @IsTest
  static void receivedAtCannotBeInTheFuture() {
    Maintenance_Request__c request = newRequest();
    request.Received_At__c = Datetime.now().addHours(2);

    Assert.areEqual(
      'Received date and time can\'t be in the future.',
      insertError(request),
      'VR-REQ-009'
    );
  }

  @IsTest
  static void decommissionedAssetCannotBeChosen() {
    Id chillerId = assetId('Chiller 1');
    User runner = [
      SELECT Id
      FROM User
      WHERE LastName = :FieldOpsTestData.GROUP_OPERATIONS_MANAGER
      WITH SYSTEM_MODE
      LIMIT 1
    ];
    System.runAs(runner) {
      Database.update(
        new Equipment__c(Id = chillerId, Status__c = 'Decommissioned'),
        AccessLevel.USER_MODE
      );
    }
    Maintenance_Request__c request = newRequest();
    request.Equipment__c = chillerId;

    Assert.areEqual(
      'This asset is decommissioned and can\'t be used on new jobs.',
      insertError(request),
      'VR-AST-004, AC-AST-004'
    );
  }

  @IsTest
  static void criticalPriorityNeedsThePermission() {
    Maintenance_Request__c request = newRequest();
    request.Priority__c = 'Critical';
    Database.SaveResult result;
    User runner = [
      SELECT Id
      FROM User
      WHERE LastName = :JUNIOR
      WITH SYSTEM_MODE
      LIMIT 1
    ];
    System.runAs(runner) {
      result = Database.insert(request, false, AccessLevel.USER_MODE);
    }

    Assert.areEqual(
      'Only coordinators and managers can set Critical priority.',
      result.getErrors()[0].getMessage(),
      'FR-REQ-004.2'
    );
  }
}
