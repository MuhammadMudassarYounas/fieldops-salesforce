/**
 * Tests the primary contact rule VR-CUS-001 (FR-CUS-002.2).
 */
@IsTest
private class CustomerContactServiceTest {
  private static Contact reload(Id contactId) {
    return [
      SELECT Id, Contact_Roles__c, Active__c
      FROM Contact
      WHERE Id = :contactId
      WITH SYSTEM_MODE
    ];
  }

  private static String saveError(Database.SaveResult result) {
    return result.isSuccess() ? '' : result.getErrors()[0].getMessage();
  }

  @IsTest
  static void firstContactWithoutPrimaryIsBlocked() {
    Account customer = FieldOpsTestData.createCustomer('Al Noor Towers LLC');

    Test.startTest();
    Database.SaveResult result = Database.insert(
      FieldOpsTestData.newContact(customer.Id, 'Site Only', 'Site Contact'),
      false,
      AccessLevel.SYSTEM_MODE
    );
    Test.stopTest();

    Assert.areEqual(
      System.Label.FO360_Error_Primary_Contact_Required,
      saveError(result),
      'VR-CUS-001: a customer needs an active primary contact'
    );
  }

  @IsTest
  static void firstContactWithPrimaryIsSaved() {
    Account customer = FieldOpsTestData.createCustomer('Al Noor Towers LLC');

    Test.startTest();
    Database.SaveResult result = Database.insert(
      FieldOpsTestData.newContact(customer.Id, 'Main', 'Primary;Billing'),
      false,
      AccessLevel.SYSTEM_MODE
    );
    Test.stopTest();

    Assert.isTrue(result.isSuccess(), saveError(result));
  }

  @IsTest
  static void newPrimaryRemovesPrimaryFromPreviousContact() {
    Account customer = FieldOpsTestData.createCustomer('Al Noor Towers LLC');
    Contact previous = FieldOpsTestData.newContact(
      customer.Id,
      'Previous',
      'Primary;Authorised Requester'
    );
    Database.insert(previous, AccessLevel.SYSTEM_MODE);

    Test.startTest();
    Contact replacement = FieldOpsTestData.newContact(
      customer.Id,
      'Replacement',
      'Primary'
    );
    Database.insert(replacement, AccessLevel.SYSTEM_MODE);
    Test.stopTest();

    Assert.areEqual(
      'Authorised Requester',
      reload(previous.Id).Contact_Roles__c,
      'The previous primary keeps its other roles but is no longer Primary'
    );
    Assert.areEqual('Primary', reload(replacement.Id).Contact_Roles__c);
  }

  @IsTest
  static void existingContactCanBeMadePrimary() {
    Account customer = FieldOpsTestData.createCustomer('Al Noor Towers LLC');
    Contact previous = FieldOpsTestData.newContact(
      customer.Id,
      'Previous',
      'Primary;Billing'
    );
    Contact other = FieldOpsTestData.newContact(
      customer.Id,
      'Other',
      'Site Contact'
    );
    Database.insert(
      new List<Contact>{ previous, other },
      AccessLevel.SYSTEM_MODE
    );

    Test.startTest();
    other.Contact_Roles__c = 'Site Contact;Primary';
    Database.update(other, AccessLevel.SYSTEM_MODE);
    Test.stopTest();

    Assert.areEqual('Billing', reload(previous.Id).Contact_Roles__c);
  }

  @IsTest
  static void previousPrimaryWithNoOtherRoleBlocksTheChange() {
    Account customer = FieldOpsTestData.createCustomer('Al Noor Towers LLC');
    Database.insert(
      FieldOpsTestData.newContact(customer.Id, 'Only Primary', 'Primary'),
      AccessLevel.SYSTEM_MODE
    );

    Test.startTest();
    Database.SaveResult result = Database.insert(
      FieldOpsTestData.newContact(customer.Id, 'Replacement', 'Primary'),
      false,
      AccessLevel.SYSTEM_MODE
    );
    Test.stopTest();

    Assert.isFalse(result.isSuccess(), 'The change must be blocked');
    Assert.isTrue(
      saveError(result).contains('Only Primary'),
      'The message names the current primary contact: ' + saveError(result)
    );
  }

  @IsTest
  static void twoPrimariesInOneSaveAreBlocked() {
    Account customer = FieldOpsTestData.createCustomer('Al Noor Towers LLC');

    Test.startTest();
    List<Database.SaveResult> results = Database.insert(
      new List<Contact>{
        FieldOpsTestData.newContact(customer.Id, 'First', 'Primary'),
        FieldOpsTestData.newContact(customer.Id, 'Second', 'Primary')
      },
      false,
      AccessLevel.SYSTEM_MODE
    );
    Test.stopTest();

    Assert.isTrue(results[0].isSuccess(), saveError(results[0]));
    Assert.areEqual(
      System.Label.FO360_Error_One_Primary_Per_Save,
      saveError(results[1])
    );
  }

  @IsTest
  static void newPrimarySavedWithTheCurrentPrimaryIsBlocked() {
    Account customer = FieldOpsTestData.createCustomer('Al Noor Towers LLC');
    Contact current = FieldOpsTestData.newContact(
      customer.Id,
      'Current',
      'Primary;Billing'
    );
    Contact other = FieldOpsTestData.newContact(
      customer.Id,
      'Other',
      'Site Contact'
    );
    Database.insert(
      new List<Contact>{ current, other },
      AccessLevel.SYSTEM_MODE
    );
    current.Title = 'Facility Manager';
    other.Contact_Roles__c = 'Primary;Site Contact';

    Test.startTest();
    List<Database.SaveResult> currentFirst = Database.update(
      new List<Contact>{ current, other },
      false,
      AccessLevel.SYSTEM_MODE
    );
    List<Database.SaveResult> currentLast = Database.update(
      new List<Contact>{ other, current },
      false,
      AccessLevel.SYSTEM_MODE
    );
    Test.stopTest();

    Assert.isTrue(currentFirst[0].isSuccess(), saveError(currentFirst[0]));
    Assert.areEqual(
      System.Label.FO360_Error_One_Primary_Per_Save,
      saveError(currentFirst[1])
    );
    Assert.areEqual(
      System.Label.FO360_Error_One_Primary_Per_Save,
      saveError(currentLast[0]),
      'The order of the records must not matter'
    );
    Assert.isTrue(currentLast[1].isSuccess(), saveError(currentLast[1]));
    Assert.areEqual('Primary;Billing', reload(current.Id).Contact_Roles__c);
    Assert.areEqual('Site Contact', reload(other.Id).Contact_Roles__c);
  }

  @IsTest
  static void primaryCanBeSwappedInOneSave() {
    Account customer = FieldOpsTestData.createCustomer('Al Noor Towers LLC');
    Contact current = FieldOpsTestData.newContact(
      customer.Id,
      'Current',
      'Primary;Billing'
    );
    Contact other = FieldOpsTestData.newContact(
      customer.Id,
      'Other',
      'Site Contact'
    );
    Database.insert(
      new List<Contact>{ current, other },
      AccessLevel.SYSTEM_MODE
    );

    Test.startTest();
    current.Contact_Roles__c = 'Billing';
    other.Contact_Roles__c = 'Primary;Site Contact';
    Database.update(
      new List<Contact>{ current, other },
      AccessLevel.SYSTEM_MODE
    );
    Test.stopTest();

    Assert.areEqual('Billing', reload(current.Id).Contact_Roles__c);
    Assert.areEqual('Primary;Site Contact', reload(other.Id).Contact_Roles__c);
  }

  @IsTest
  static void deactivatingPrimaryWhileOthersAreActiveIsBlocked() {
    Account customer = FieldOpsTestData.createCustomer('Al Noor Towers LLC');
    Contact primary = FieldOpsTestData.newContact(
      customer.Id,
      'Main',
      'Primary'
    );
    Database.insert(
      new List<Contact>{
        primary,
        FieldOpsTestData.newContact(customer.Id, 'Other', 'Site Contact')
      },
      AccessLevel.SYSTEM_MODE
    );

    Test.startTest();
    primary.Active__c = false;
    Database.SaveResult result = Database.update(
      primary,
      false,
      AccessLevel.SYSTEM_MODE
    );
    Test.stopTest();

    Assert.areEqual(
      System.Label.FO360_Error_Primary_Contact_Required,
      saveError(result)
    );
  }

  @IsTest
  static void deactivatingTheOnlyContactIsAllowed() {
    Account customer = FieldOpsTestData.createCustomer('Al Noor Towers LLC');
    Contact primary = FieldOpsTestData.newContact(
      customer.Id,
      'Main',
      'Primary'
    );
    Database.insert(primary, AccessLevel.SYSTEM_MODE);

    Test.startTest();
    primary.Active__c = false;
    Database.SaveResult result = Database.update(
      primary,
      false,
      AccessLevel.SYSTEM_MODE
    );
    Test.stopTest();

    Assert.isTrue(result.isSuccess(), saveError(result));
  }

  @IsTest
  static void deletingPrimaryWhileOthersAreActiveIsBlocked() {
    Account customer = FieldOpsTestData.createCustomer('Al Noor Towers LLC');
    Contact primary = FieldOpsTestData.newContact(
      customer.Id,
      'Main',
      'Primary'
    );
    Database.insert(
      new List<Contact>{
        primary,
        FieldOpsTestData.newContact(customer.Id, 'Other', 'Billing')
      },
      AccessLevel.SYSTEM_MODE
    );

    Test.startTest();
    Database.DeleteResult result = Database.delete(
      primary,
      false,
      AccessLevel.SYSTEM_MODE
    );
    Test.stopTest();

    Assert.isFalse(result.isSuccess(), 'Deleting the primary must be blocked');
    Assert.areEqual(
      System.Label.FO360_Error_Primary_Contact_Required,
      result.getErrors()[0].getMessage()
    );
  }

  @IsTest
  static void restoredContactIsCheckedLikeANewOne() {
    Account customer = FieldOpsTestData.createCustomerWithPrimary(
      'Al Noor Towers LLC'
    );
    Contact site = FieldOpsTestData.newContact(
      customer.Id,
      'Site',
      'Site Contact'
    );
    Database.insert(site, AccessLevel.SYSTEM_MODE);
    Database.delete(site, AccessLevel.SYSTEM_MODE);

    Test.startTest();
    Database.UndeleteResult result = Database.undelete(
      site,
      false,
      AccessLevel.SYSTEM_MODE
    );
    Test.stopTest();

    Assert.isTrue(
      result.isSuccess(),
      'A restored contact with a role is saved'
    );
  }

  @IsTest
  static void movingPrimaryToAnotherCustomerIsBlocked() {
    Account source = FieldOpsTestData.createCustomer('Source Customer');
    Account target = FieldOpsTestData.createCustomerWithPrimary(
      'Target Customer'
    );
    Contact primary = FieldOpsTestData.newContact(source.Id, 'Main', 'Primary');
    Database.insert(
      new List<Contact>{
        primary,
        FieldOpsTestData.newContact(source.Id, 'Stays', 'Site Contact;Billing')
      },
      AccessLevel.SYSTEM_MODE
    );

    Test.startTest();
    primary.AccountId = target.Id;
    Database.SaveResult result = Database.update(
      primary,
      false,
      AccessLevel.SYSTEM_MODE
    );
    Test.stopTest();

    Assert.areEqual(
      System.Label.FO360_Error_Primary_Contact_Required,
      saveError(result),
      'The source customer would be left without a primary contact'
    );
  }

  @IsTest
  static void contactsOfOtherAccountsAreNotChecked() {
    Account other = FieldOpsTestData.createOtherAccount('Not a customer');

    Database.SaveResult result;

    Test.startTest();
    // runAs separates this save from the user created above (mixed DML rule).
    System.runAs(new User(Id = UserInfo.getUserId())) {
      result = Database.insert(
        new Contact(AccountId = other.Id, LastName = 'Anyone'),
        false,
        AccessLevel.SYSTEM_MODE
      );
    }
    Test.stopTest();

    Assert.isTrue(result.isSuccess(), saveError(result));
  }

  @IsTest
  static void bulkLoadOf200CustomersWithContacts() {
    List<Account> customers = new List<Account>();
    for (Integer i = 0; i < 200; i++) {
      customers.add(FieldOpsTestData.newCustomer('Bulk Customer ' + i));
    }
    Database.insert(customers, AccessLevel.SYSTEM_MODE);
    List<Contact> contacts = new List<Contact>();
    for (Account customer : customers) {
      contacts.add(
        FieldOpsTestData.newContact(
          customer.Id,
          'Primary ' + contacts.size(),
          'Primary'
        )
      );
      contacts.add(
        FieldOpsTestData.newContact(
          customer.Id,
          'Site ' + contacts.size(),
          'Site Contact'
        )
      );
    }

    Database.DMLOptions options = new Database.DMLOptions();
    options.DuplicateRuleHeader.allowSave = true;

    Test.startTest();
    Database.insert(contacts, options, AccessLevel.SYSTEM_MODE);
    Test.stopTest();

    Assert.areEqual(
      200,
      [
        SELECT COUNT()
        FROM Contact
        WHERE Contact_Roles__c INCLUDES ('Primary')
        WITH SYSTEM_MODE
      ],
      'One primary per customer'
    );
  }

  @IsTest
  static void isActivePrimaryChecksRoleAndActiveFlag() {
    Contact contact = new Contact(
      Contact_Roles__c = 'Billing;Primary',
      Active__c = true
    );
    Assert.isTrue(CustomerContactService.isActivePrimary(contact));
    contact.Active__c = false;
    Assert.isFalse(CustomerContactService.isActivePrimary(contact));
    contact.Active__c = true;
    contact.Contact_Roles__c = null;
    Assert.isFalse(CustomerContactService.isActivePrimary(contact));
  }
}
