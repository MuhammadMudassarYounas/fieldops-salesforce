/**
 * Access tests for customers and contacts, run as real users of each persona
 * (FO360-SEC-001 object access and field access).
 */
@IsTest
private class CustomerAccessTest {
  @TestSetup
  static void setup() {
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_OPERATIONS_MANAGER);
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_SERVICE_COORDINATOR);
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_FIELD_TECHNICIAN);
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_VENDOR_MANAGER);
    FieldOpsTestData.createUser(FieldOpsTestData.GROUP_FINANCE_MANAGER);
    System.runAs(new User(Id = UserInfo.getUserId())) {
      FieldOpsTestData.createCustomerWithPrimary('Al Noor Towers LLC');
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

  private static Account existingCustomer() {
    return [SELECT Id FROM Account WITH SYSTEM_MODE LIMIT 1];
  }

  @IsTest
  static void coordinatorCanCreateCustomerWithContact() {
    System.runAs(userOf(FieldOpsTestData.GROUP_SERVICE_COORDINATOR)) {
      Account customer = FieldOpsTestData.newCustomer('Coordinator Customer');
      Database.insert(customer, AccessLevel.USER_MODE);
      Database.SaveResult result = Database.insert(
        FieldOpsTestData.newContact(customer.Id, 'Main', 'Primary'),
        false,
        AccessLevel.USER_MODE
      );
      Assert.isTrue(result.isSuccess(), String.valueOf(result.getErrors()));

      Assert.areEqual(
        1,
        [
          SELECT COUNT()
          FROM Contact
          WHERE AccountId = :customer.Id
          WITH USER_MODE
        ],
        'US-CUS-001: coordinator creates a customer with its contacts'
      );
    }
  }

  @IsTest
  static void technicianCanReadButNotEditCustomers() {
    Account customer = existingCustomer();
    System.runAs(userOf(FieldOpsTestData.GROUP_FIELD_TECHNICIAN)) {
      Assert.areEqual(
        1,
        [SELECT COUNT() FROM Account WHERE Id = :customer.Id WITH USER_MODE],
        'Technicians can look customers up'
      );
      Assert.isFalse(Schema.SObjectType.Account.isUpdateable());
      Assert.isFalse(Schema.SObjectType.Account.isCreateable());
      Assert.isFalse(Schema.SObjectType.Contact.isUpdateable());
    }
  }

  @IsTest
  static void taxNumberIsHiddenFromTechniciansAndVendorManagers() {
    Assert.isFalse(
      seesRestrictedCustomerFields(FieldOpsTestData.GROUP_FIELD_TECHNICIAN),
      'Technicians must not see the tax number or SLA tier'
    );
    Assert.isFalse(
      seesRestrictedCustomerFields(FieldOpsTestData.GROUP_VENDOR_MANAGER),
      'Vendor managers must not see the tax number or SLA tier'
    );
  }

  /** True when the persona can see the tax number or the SLA tier. */
  private static Boolean seesRestrictedCustomerFields(String accessGroup) {
    Boolean visible;
    System.runAs(userOf(accessGroup)) {
      visible =
        Schema.SObjectType.Account.fields.Tax_Number__c.isAccessible() ||
        Schema.SObjectType.Account.fields.SLA_Tier__c.isAccessible();
    }
    return visible;
  }

  @IsTest
  static void financeReadsTaxNumberButCannotEditCustomers() {
    System.runAs(userOf(FieldOpsTestData.GROUP_FINANCE_MANAGER)) {
      Assert.isTrue(
        Schema.SObjectType.Account.fields.Tax_Number__c.isAccessible()
      );
      Assert.isTrue(
        Schema.SObjectType.Account.fields.SLA_Tier__c.isAccessible()
      );
      Assert.isFalse(Schema.SObjectType.Account.isUpdateable());
    }
  }

  @IsTest
  static void onlyOperationsManagerEditsSlaTier() {
    System.runAs(userOf(FieldOpsTestData.GROUP_OPERATIONS_MANAGER)) {
      Assert.isTrue(
        Schema.SObjectType.Account.fields.SLA_Tier__c.isUpdateable(),
        'Operations Managers set contract terms'
      );
    }
    System.runAs(userOf(FieldOpsTestData.GROUP_SERVICE_COORDINATOR)) {
      Assert.isTrue(
        Schema.SObjectType.Account.fields.SLA_Tier__c.isAccessible()
      );
      Assert.isFalse(
        Schema.SObjectType.Account.fields.SLA_Tier__c.isUpdateable(),
        'Coordinators see but cannot change the SLA tier'
      );
      Assert.isFalse(
        Schema.SObjectType.Account.fields.Tax_Number__c.isUpdateable(),
        'Only administrators edit the tax number'
      );
    }
  }

  @IsTest
  static void nobodyButAdministratorsDeletesCustomers() {
    Assert.isFalse(
      canDeleteCustomers(FieldOpsTestData.GROUP_OPERATIONS_MANAGER),
      'Operations managers must not delete customers (SP-001)'
    );
    Assert.isFalse(
      canDeleteCustomers(FieldOpsTestData.GROUP_SERVICE_COORDINATOR),
      'Coordinators must not delete customers (SP-001)'
    );
    Assert.isFalse(
      canDeleteCustomers(FieldOpsTestData.GROUP_FINANCE_MANAGER),
      'Finance managers must not delete customers (SP-001)'
    );
  }

  /** True when the persona can delete customers or contacts. */
  private static Boolean canDeleteCustomers(String accessGroup) {
    Boolean deletable;
    System.runAs(userOf(accessGroup)) {
      deletable =
        Schema.SObjectType.Account.isDeletable() ||
        Schema.SObjectType.Contact.isDeletable();
    }
    return deletable;
  }
}
