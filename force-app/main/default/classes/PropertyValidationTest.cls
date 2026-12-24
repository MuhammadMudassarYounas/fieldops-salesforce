/**
 * Tests property rules (FR-PRO-001, FR-PRO-002, VR-PRO-001, VR-PRO-004, AC-PRO-001).
 */
@IsTest
private class PropertyValidationTest {
  @TestSetup
  static void setup() {
    FieldOpsTestData.createCustomerWithPrimary('Al Noor Towers LLC');
    Account onHold = FieldOpsTestData.createCustomerWithPrimary(
      'Pearl Coast Schools'
    );
    onHold.Customer_Status__c = 'On Hold';
    Database.update(onHold, AccessLevel.SYSTEM_MODE);
  }

  private static Account customer(String name) {
    return [
      SELECT Id
      FROM Account
      WHERE Name = :name
      WITH SYSTEM_MODE
    ];
  }

  private static String saveError(Database.SaveResult result) {
    return result.isSuccess() ? '' : result.getErrors()[0].getMessage();
  }

  @IsTest
  static void propertyGetsAReferenceNumber() {
    Property__c property = FieldOpsTestData.createProperty(
      customer('Al Noor Towers LLC').Id,
      'Marina Heights Tower'
    );

    String reference = [
      SELECT Property_Number__c
      FROM Property__c
      WHERE Id = :property.Id
      WITH SYSTEM_MODE
    ]
    .Property_Number__c;
    Assert.isTrue(
      Pattern.matches('PRP-\\d{5,}', reference),
      'AC-PRO-001: PRP- number, got ' + reference
    );
    Assert.areEqual(
      'Active',
      ((Property__c) Property__c.SObjectType.newSObject(null, true)).Status__c,
      'Status defaults to Active'
    );
  }

  @IsTest
  static void propertiesNeedAnActiveCustomer() {
    Database.SaveResult result = Database.insert(
      FieldOpsTestData.newProperty(
        customer('Pearl Coast Schools').Id,
        'School Campus'
      ),
      false,
      AccessLevel.SYSTEM_MODE
    );

    Assert.areEqual(
      'You can only add properties to active customers.',
      saveError(result),
      'VR-PRO-001'
    );
  }

  @IsTest
  static void accountsThatAreNotCustomersCannotOwnProperties() {
    Account supplier = FieldOpsTestData.createOtherAccount('Supplier');

    Database.SaveResult result;
    // createOtherAccount inserts a user; runAs avoids a mixed DML error here.
    System.runAs(new User(Id = UserInfo.getUserId())) {
      result = Database.insert(
        FieldOpsTestData.newProperty(supplier.Id, 'Supplier Site'),
        false,
        AccessLevel.SYSTEM_MODE
      );
    }

    Assert.areEqual(
      'You can only add properties to active customers.',
      saveError(result),
      'VR-PRO-001: only customer accounts can own properties'
    );
  }

  @IsTest
  static void existingPropertyStaysEditableWhenCustomerIsOnHold() {
    Account active = customer('Al Noor Towers LLC');
    Property__c property = FieldOpsTestData.createProperty(
      active.Id,
      'Marina Heights Tower'
    );
    active.Customer_Status__c = 'On Hold';
    Database.update(active, AccessLevel.SYSTEM_MODE);

    property.Access_Instructions__c = 'Security desk at gate 2';
    Database.SaveResult result = Database.update(
      property,
      false,
      AccessLevel.SYSTEM_MODE
    );

    Assert.isTrue(result.isSuccess(), saveError(result));
  }

  @IsTest
  static void siteContactMustBelongToTheCustomer() {
    Id otherCustomerContact = [
      SELECT Id
      FROM Contact
      WHERE Account.Name = 'Pearl Coast Schools'
      WITH SYSTEM_MODE
      LIMIT 1
    ]
    .Id;
    Property__c property = FieldOpsTestData.newProperty(
      customer('Al Noor Towers LLC').Id,
      'Marina Heights Tower'
    );
    property.Site_Contact__c = otherCustomerContact;

    Database.SaveResult result = Database.insert(
      property,
      false,
      AccessLevel.SYSTEM_MODE
    );

    Assert.isFalse(result.isSuccess(), 'VR-PRO-004 must block the save');
    Assert.isTrue(
      saveError(result).contains('contact') ||
      saveError(result).contains('Contact'),
      'VR-PRO-004 message: ' + saveError(result)
    );
  }

  @IsTest
  static void siteContactOfTheSameCustomerIsAccepted() {
    Account active = customer('Al Noor Towers LLC');
    Property__c property = FieldOpsTestData.newProperty(
      active.Id,
      'Marina Heights Tower'
    );
    property.Site_Contact__c = [
      SELECT Id
      FROM Contact
      WHERE AccountId = :active.Id
      WITH SYSTEM_MODE
      LIMIT 1
    ]
    .Id;

    Database.SaveResult result = Database.insert(
      property,
      false,
      AccessLevel.SYSTEM_MODE
    );

    Assert.isTrue(result.isSuccess(), saveError(result));
  }

  @IsTest
  static void customerWithPropertiesCannotBeDeleted() {
    Account active = customer('Al Noor Towers LLC');
    FieldOpsTestData.createProperty(active.Id, 'Marina Heights Tower');

    Database.DeleteResult result = Database.delete(
      active,
      false,
      AccessLevel.SYSTEM_MODE
    );

    Assert.isFalse(
      result.isSuccess(),
      'Properties keep their customer: delete is restricted'
    );
  }
}
