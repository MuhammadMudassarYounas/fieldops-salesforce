/**
 * Access tests for properties and service locations, run as real users of each persona
 * (FO360-SEC-001 object access, field access and action permissions).
 */
@IsTest
private class PropertyAccessTest {
  @TestSetup
  static void setup() {
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_OPERATIONS_MANAGER);
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_SERVICE_COORDINATOR);
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_FIELD_TECHNICIAN);
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_VENDOR_MANAGER);
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_FINANCE_MANAGER);
    System.runAs(new User(Id = UserInfo.getUserId())) {
      Account customer = FieldOpsTestData.createCustomerWithPrimary(
        'Al Noor Towers LLC'
      );
      FieldOpsTestData.createCustomerWithPrimary('Gulf Horizon Hotels');
      Property__c property = FieldOpsTestData.newProperty(
        customer.Id,
        'Marina Heights Tower'
      );
      property.Access_Instructions__c = 'Gate code 4821';
      Database.insert(property, AccessLevel.SYSTEM_MODE);
      FieldOpsTestData.createLocation(property.Id, 'Tower B', null);
    }
  }

  private static User userOf(String permissionSetGroupName) {
    return [
      SELECT Id
      FROM User
      WHERE LastName = :permissionSetGroupName AND IsActive = TRUE
      WITH SYSTEM_MODE
      ORDER BY CreatedDate DESC
      LIMIT 1
    ];
  }

  private static Property__c property() {
    return [
      SELECT Id, Customer__c
      FROM Property__c
      WITH SYSTEM_MODE
      LIMIT 1
    ];
  }

  private static Id otherCustomerId() {
    return [
      SELECT Id
      FROM Account
      WHERE Name = 'Gulf Horizon Hotels'
      WITH SYSTEM_MODE
    ]
    .Id;
  }

  @IsTest
  static void coordinatorCreatesPropertyWithLocations() {
    Id customerId = property().Customer__c;
    System.runAs(userOf(FieldOpsTestData.GROUP_SERVICE_COORDINATOR)) {
      Property__c created = FieldOpsTestData.newProperty(
        customerId,
        'Coordinator Site'
      );
      created.Access_Instructions__c = 'Reception on ground floor';
      Database.insert(created, AccessLevel.USER_MODE);
      Database.insert(
        FieldOpsTestData.newLocation(created.Id, 'Block A', null),
        AccessLevel.USER_MODE
      );

      Assert.areEqual(
        1,
        [
          SELECT COUNT()
          FROM Service_Location__c
          WHERE Property__c = :created.Id
          WITH USER_MODE
        ],
        'US-PRO-001 and US-PRO-002'
      );
    }
  }

  @IsTest
  static void technicianReadsAccessInstructionsButCannotEdit() {
    Id propertyId = property().Id;
    System.runAs(userOf(FieldOpsTestData.GROUP_FIELD_TECHNICIAN)) {
      Property__c seen = [
        SELECT Access_Instructions__c
        FROM Property__c
        WHERE Id = :propertyId
        WITH USER_MODE
      ];
      Assert.areEqual(
        'Gate code 4821',
        seen.Access_Instructions__c,
        'Technicians need the gate code on site'
      );
      Assert.isFalse(Schema.SObjectType.Property__c.isUpdateable());
      Assert.isFalse(Schema.SObjectType.Service_Location__c.isCreateable());
    }
  }

  @IsTest
  static void accessInstructionsHiddenFromFinanceAndVendors() {
    Assert.isFalse(
      seesAccessInstructions(FieldOpsTestData.GROUP_FINANCE_MANAGER),
      'Finance does not need gate codes'
    );
    Assert.isFalse(
      seesAccessInstructions(FieldOpsTestData.GROUP_VENDOR_MANAGER),
      'Vendor managers do not need gate codes'
    );
  }

  private static Boolean seesAccessInstructions(String accessGroup) {
    Boolean visible;
    System.runAs(userOf(accessGroup)) {
      visible = Schema.SObjectType.Property__c.fields.Access_Instructions__c.isAccessible();
    }
    return visible;
  }

  @IsTest
  static void vendorManagerReadsServiceLocations() {
    System.runAs(userOf(FieldOpsTestData.GROUP_VENDOR_MANAGER)) {
      Assert.areEqual(
        1,
        [SELECT COUNT() FROM Service_Location__c WITH USER_MODE],
        'Vendor managers see where subcontracted jobs are'
      );
    }
  }

  @IsTest
  static void onlyOperationsManagerMovesPropertyToAnotherCustomer() {
    Property__c moved = property();
    moved.Customer__c = otherCustomerId();

    Assert.areEqual(
      'Only managers can move a property to another customer.',
      moveError(moved, FieldOpsTestData.GROUP_SERVICE_COORDINATOR),
      'FR-PRO-002.1: coordinators cannot move properties'
    );
    Assert.areEqual(
      '',
      moveError(moved, FieldOpsTestData.GROUP_OPERATIONS_MANAGER),
      'FR-PRO-002.1: managers can move properties'
    );
  }

  /** The error message when the persona moves the property, or '' when the move is allowed. */
  private static String moveError(Property__c moved, String accessGroup) {
    Database.SaveResult result;
    System.runAs(userOf(accessGroup)) {
      Savepoint before = Database.setSavepoint();
      result = Database.update(
        new Property__c(Id = moved.Id, Customer__c = moved.Customer__c),
        false,
        AccessLevel.USER_MODE
      );
      Database.rollback(before);
    }
    return result.isSuccess() ? '' : result.getErrors()[0].getMessage();
  }

  @IsTest
  static void nobodyButAdministratorsDeletesProperties() {
    Assert.isFalse(
      canDeleteProperties(FieldOpsTestData.GROUP_OPERATIONS_MANAGER),
      'SP-001'
    );
    Assert.isFalse(
      canDeleteProperties(FieldOpsTestData.GROUP_SERVICE_COORDINATOR),
      'SP-001'
    );
  }

  private static Boolean canDeleteProperties(String accessGroup) {
    Boolean deletable;
    System.runAs(userOf(accessGroup)) {
      deletable =
        Schema.SObjectType.Property__c.isDeletable() ||
        Schema.SObjectType.Service_Location__c.isDeletable();
    }
    return deletable;
  }
}
