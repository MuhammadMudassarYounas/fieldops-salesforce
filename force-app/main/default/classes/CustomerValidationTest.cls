/**
 * Tests customer and contact validation rules and fields (FR-CUS-001, FR-CUS-002, AC-CUS-001).
 */
@IsTest
private class CustomerValidationTest {
  private static String saveError(Database.SaveResult result) {
    return result.isSuccess() ? '' : result.getErrors()[0].getMessage();
  }

  @IsTest
  static void validCustomerIsSavedAsActive() {
    Database.SaveResult result = Database.insert(
      FieldOpsTestData.newCustomer('Al Noor Towers LLC'),
      false,
      AccessLevel.SYSTEM_MODE
    );

    Assert.isTrue(result.isSuccess(), saveError(result));
  }

  @IsTest
  static void customerStatusDefaultsToActive() {
    Account customer = (Account) Account.SObjectType.newSObject(
      FieldOpsTestData.customerRecordTypeId(),
      true
    );
    Assert.areEqual(
      'Active',
      customer.Customer_Status__c,
      'FR-CUS-005.2 default status'
    );
  }

  @IsTest
  static void customerTypeIsRequired() {
    Account customer = FieldOpsTestData.newCustomer('No Type');
    customer.Customer_Type__c = null;

    Database.SaveResult result = Database.insert(
      customer,
      false,
      AccessLevel.SYSTEM_MODE
    );

    Assert.areEqual('Select a customer type.', saveError(result));
  }

  @IsTest
  static void customerStatusIsRequired() {
    Account customer = FieldOpsTestData.newCustomer('No Status');
    customer.Customer_Status__c = null;

    Database.SaveResult result = Database.insert(
      customer,
      false,
      AccessLevel.SYSTEM_MODE
    );

    Assert.areEqual('Select a customer status.', saveError(result));
  }

  @IsTest
  static void countryIsRequired() {
    Account customer = FieldOpsTestData.newCustomer('No Country');
    customer.Country__c = null;

    Database.SaveResult result = Database.insert(
      customer,
      false,
      AccessLevel.SYSTEM_MODE
    );

    Assert.areEqual('Select the customer\'s country.', saveError(result));
  }

  @IsTest
  static void otherAccountsDoNotNeedCustomerFields() {
    Database.SaveResult result = Database.insert(
      new Account(Name = 'Not a customer'),
      false,
      AccessLevel.SYSTEM_MODE
    );
    Assert.isTrue(result.isSuccess(), saveError(result));
  }

  @IsTest
  static void customerContactNeedsEmail() {
    Account customer = FieldOpsTestData.createCustomer('Al Noor Towers LLC');
    Contact contact = FieldOpsTestData.newContact(
      customer.Id,
      'Main',
      'Primary'
    );
    contact.Email = null;

    Database.SaveResult result = Database.insert(
      contact,
      false,
      AccessLevel.SYSTEM_MODE
    );

    Assert.areEqual(
      'Enter an email address. Customer contacts need one for notifications.',
      saveError(result)
    );
  }

  @IsTest
  static void customerContactNeedsARole() {
    Account customer = FieldOpsTestData.createCustomer('Al Noor Towers LLC');
    Contact contact = FieldOpsTestData.newContact(customer.Id, 'Main', null);

    Database.SaveResult result = Database.insert(
      contact,
      false,
      AccessLevel.SYSTEM_MODE
    );

    Assert.areEqual('Select at least one contact role.', saveError(result));
  }

  @IsTest
  static void authorisedRequesterNeedsRoleAndActive() {
    Account customer = FieldOpsTestData.createCustomer('Al Noor Towers LLC');
    Contact requester = FieldOpsTestData.newContact(
      customer.Id,
      'Requester',
      'Primary;Authorised Requester'
    );
    Contact siteOnly = FieldOpsTestData.newContact(
      customer.Id,
      'Site',
      'Site Contact'
    );
    Database.insert(
      new List<Contact>{ requester, siteOnly },
      AccessLevel.SYSTEM_MODE
    );

    Map<Id, Contact> saved = new Map<Id, Contact>(
      [
        SELECT Id, Is_Authorised_Requester__c
        FROM Contact
        WHERE AccountId = :customer.Id
        WITH SYSTEM_MODE
      ]
    );
    Assert.isTrue(saved.get(requester.Id).Is_Authorised_Requester__c);
    Assert.isFalse(
      saved.get(siteOnly.Id).Is_Authorised_Requester__c,
      'FR-CUS-002.3 / AC-CUS-003: only Authorised Requesters can raise requests'
    );

    siteOnly.Contact_Roles__c = 'Site Contact;Authorised Requester';
    siteOnly.Active__c = false;
    Database.update(siteOnly, AccessLevel.SYSTEM_MODE);
    Assert.isFalse(
      [
        SELECT Is_Authorised_Requester__c
        FROM Contact
        WHERE Id = :siteOnly.Id
        WITH SYSTEM_MODE
      ]
      .Is_Authorised_Requester__c,
      'Inactive contacts are never authorised requesters'
    );
  }
}
