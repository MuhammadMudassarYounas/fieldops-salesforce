/**
 * Test data factory shared by every FieldOps 360 test class.
 *
 * `new...` methods build records without saving them; `create...` methods save them in system mode,
 * because setup data must not depend on the running user's access (API 68 runs DML in user mode).
 */
@IsTest
public class FieldOpsTestData {
  public static final String GROUP_OPERATIONS_MANAGER = 'FO360_Operations_Manager';
  public static final String GROUP_SERVICE_COORDINATOR = 'FO360_Service_Coordinator';
  public static final String GROUP_FIELD_TECHNICIAN = 'FO360_Field_Technician';
  public static final String GROUP_VENDOR_MANAGER = 'FO360_Vendor_Manager';
  public static final String GROUP_FINANCE_MANAGER = 'FO360_Finance_Manager';

  private static final String MINIMUM_ACCESS_PROFILE = 'Minimum Access - Salesforce';
  private static Integer uniqueCounter = 0;

  /**
   * Lets a test record save past duplicate rules that only alert. Apex saves are blocked by such
   * rules unless they allow it, while a user clicking Save would see the alert and could continue.
   */
  public static SObject allowDuplicates(SObject record) {
    Database.DMLOptions options = new Database.DMLOptions();
    options.DuplicateRuleHeader.allowSave = true;
    record.setOptions(options);
    return record;
  }

  public static Id customerRecordTypeId() {
    return Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName()
      .get('Customer')
      .getRecordTypeId();
  }

  /**
   * Saves an account that is not a customer. It is created by a Standard User, who does not have the
   * Customer record type, as a sales user in a client org would. Admins cannot be used: once the
   * Customer record type is their only one, every account they create is a customer.
   */
  public static Account createOtherAccount(String name) {
    User salesUser = newUser('Standard User', 'Sales User');
    insert salesUser;
    Account other = (Account) allowDuplicates(new Account(Name = name));
    System.runAs(salesUser) {
      Database.insert(other, AccessLevel.SYSTEM_MODE);
    }
    return other;
  }

  /** A valid customer: Commercial, Active, United Arab Emirates. */
  public static Account newCustomer(String name) {
    return (Account) allowDuplicates(
      new Account(
        Name = name,
        RecordTypeId = customerRecordTypeId(),
        Customer_Type__c = 'Commercial',
        Customer_Status__c = 'Active',
        Country__c = 'United Arab Emirates'
      )
    );
  }

  public static Account createCustomer(String name) {
    Account customer = newCustomer(name);
    Database.insert(customer, AccessLevel.SYSTEM_MODE);
    return customer;
  }

  /** A valid, active customer contact. `roles` is semicolon-separated, for example 'Primary;Billing'. */
  public static Contact newContact(
    Id accountId,
    String lastName,
    String roles
  ) {
    return (Contact) allowDuplicates(
      new Contact(
        AccountId = accountId,
        LastName = lastName,
        Email = lastName.replaceAll('[^A-Za-z0-9]', '').toLowerCase() +
          '@example.com',
        Contact_Roles__c = roles,
        Active__c = true
      )
    );
  }

  /** A customer with one active primary contact. */
  public static Account createCustomerWithPrimary(String name) {
    Account customer = createCustomer(name);
    Database.insert(
      newContact(customer.Id, name + ' Primary', 'Primary'),
      AccessLevel.SYSTEM_MODE
    );
    return customer;
  }

  /** A valid active property of the customer, in Dubai South. */
  public static Property__c newProperty(Id customerId, String name) {
    return new Property__c(
      Name = name,
      Customer__c = customerId,
      Property_Type__c = 'Office',
      Status__c = 'Active',
      Street__c = 'Al Marsa Street',
      City__c = 'Dubai',
      Country__c = 'United Arab Emirates',
      Service_Region__c = 'Dubai South'
    );
  }

  public static Property__c createProperty(Id customerId, String name) {
    Property__c property = newProperty(customerId, name);
    Database.insert(property, AccessLevel.SYSTEM_MODE);
    return property;
  }

  /**
   * An active service location. Top-level locations are Buildings and the others Floors; set
   * `Location_Type__c` afterwards when a test needs another type.
   */
  public static Service_Location__c newLocation(
    Id propertyId,
    String name,
    Id parentId
  ) {
    return new Service_Location__c(
      Property__c = propertyId,
      Name = name,
      Location_Type__c = parentId == null ? 'Building' : 'Floor',
      Parent_Location__c = parentId,
      Active__c = true
    );
  }

  public static Service_Location__c createLocation(
    Id propertyId,
    String name,
    Id parentId
  ) {
    Service_Location__c location = newLocation(propertyId, name, parentId);
    Database.insert(location, AccessLevel.SYSTEM_MODE);
    return location;
  }

  /** An operational, Medium-criticality HVAC asset at the property. */
  public static Equipment__c newEquipment(Id propertyId, String name) {
    return new Equipment__c(
      Name = name,
      Property__c = propertyId,
      Category__c = 'HVAC',
      Status__c = 'Operational',
      Criticality__c = 'Medium'
    );
  }

  public static Equipment__c createEquipment(Id propertyId, String name) {
    Equipment__c asset = newEquipment(propertyId, name);
    Database.insert(asset, AccessLevel.SYSTEM_MODE);
    return asset;
  }

  /**
   * Creates a user on the Minimum Access profile with one FieldOps 360 permission set group, so the
   * user's access comes only from FieldOps 360. Call outside System.runAs blocks that do data DML.
   */
  public static User createUser(String permissionSetGroupName) {
    PermissionSetGroup accessGroup = [
      SELECT Id
      FROM PermissionSetGroup
      WHERE DeveloperName = :permissionSetGroupName
      WITH SYSTEM_MODE
    ];
    Test.calculatePermissionSetGroup(accessGroup.Id);

    User user = newUser(MINIMUM_ACCESS_PROFILE, permissionSetGroupName);
    insert user;
    insert new PermissionSetAssignment(
      AssigneeId = user.Id,
      PermissionSetGroupId = accessGroup.Id
    );
    return user;
  }

  private static User newUser(String profileName, String lastName) {
    uniqueCounter++;
    String unique =
      String.valueOf(Datetime.now().getTime()) +
      '.' +
      uniqueCounter;
    return new User(
      ProfileId = [
        SELECT Id
        FROM Profile
        WHERE Name = :profileName
        WITH SYSTEM_MODE
      ]
      .Id,
      LastName = lastName,
      Alias = 'fo' + String.valueOf(uniqueCounter).leftPad(4, '0'),
      Email = 'fo360.test@example.com',
      Username = 'fo360.' + unique + '@example.com.test',
      TimeZoneSidKey = 'Asia/Dubai',
      LocaleSidKey = 'en_US',
      EmailEncodingKey = 'UTF-8',
      LanguageLocaleKey = 'en_US'
    );
  }
}
