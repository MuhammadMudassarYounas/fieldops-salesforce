/**
 * Access tests for equipment, run as real users of each persona (FO360-SEC-001 object access,
 * field access and action permissions; AST status model).
 */
@IsTest
private class EquipmentAccessTest {
  private static final String ONLY_MANAGERS = 'Only managers can decommission an asset.';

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
      Property__c property = FieldOpsTestData.createProperty(
        customer.Id,
        'Marina Heights Tower'
      );
      FieldOpsTestData.createEquipment(property.Id, 'Chiller 2 - Roof');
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

  private static Equipment__c asset() {
    return [
      SELECT Id, Property__c
      FROM Equipment__c
      WITH SYSTEM_MODE
      LIMIT 1
    ];
  }

  /** The error when the persona sets the asset's status, or '' when allowed. Rolled back. */
  private static String statusChangeError(String accessGroup, String status) {
    Database.SaveResult result;
    System.runAs(userOf(accessGroup)) {
      Savepoint before = Database.setSavepoint();
      result = Database.update(
        new Equipment__c(Id = asset().Id, Status__c = status),
        false,
        AccessLevel.USER_MODE
      );
      Database.rollback(before);
    }
    return result.isSuccess() ? '' : result.getErrors()[0].getMessage();
  }

  @IsTest
  static void coordinatorRegistersAndEditsEquipment() {
    Id propertyId = asset().Property__c;
    System.runAs(userOf(FieldOpsTestData.GROUP_SERVICE_COORDINATOR)) {
      Equipment__c created = FieldOpsTestData.newEquipment(
        propertyId,
        'Lift 1'
      );
      created.Category__c = 'Lift & escalator';
      created.Manufacturer__c = 'Otis';
      created.Serial_Number__c = 'OT-77';
      Database.insert(created, AccessLevel.USER_MODE);

      created.Status__c = 'Needs attention';
      Database.update(created, AccessLevel.USER_MODE);

      Assert.areEqual(
        'Needs attention',
        [
          SELECT Status__c
          FROM Equipment__c
          WHERE Id = :created.Id
          WITH USER_MODE
        ]
        .Status__c,
        'US-AST-001'
      );
    }
  }

  @IsTest
  static void otherPersonasOnlyReadEquipment() {
    for (
      String accessGroup : new List<String>{
        FieldOpsTestData.GROUP_FIELD_TECHNICIAN,
        FieldOpsTestData.GROUP_VENDOR_MANAGER,
        FieldOpsTestData.GROUP_FINANCE_MANAGER
      }
    ) {
      Assert.areEqual(
        'read only',
        accessOf(accessGroup),
        accessGroup + ' reads assets but does not change them'
      );
    }
  }

  private static String accessOf(String accessGroup) {
    String access;
    System.runAs(userOf(accessGroup)) {
      Integer visible = [SELECT COUNT() FROM Equipment__c WITH USER_MODE];
      Boolean changes =
        Schema.SObjectType.Equipment__c.isCreateable() ||
        Schema.SObjectType.Equipment__c.isUpdateable();
      access = visible == 1 && !changes ? 'read only' : 'other';
    }
    return access;
  }

  @IsTest
  static void operationsManagerDecommissionsAnAsset() {
    Assert.areEqual(
      '',
      statusChangeError(
        FieldOpsTestData.GROUP_OPERATIONS_MANAGER,
        'Decommissioned'
      ),
      'FO360_Decommission_Asset'
    );
  }

  @IsTest
  static void coordinatorCannotDecommissionAnAsset() {
    Assert.areEqual(
      ONLY_MANAGERS,
      statusChangeError(
        FieldOpsTestData.GROUP_SERVICE_COORDINATOR,
        'Decommissioned'
      ),
      'AST status model'
    );
  }

  @IsTest
  static void decommissionedAssetCannotReturnToService() {
    System.runAs(userOf(FieldOpsTestData.GROUP_OPERATIONS_MANAGER)) {
      Database.update(
        new Equipment__c(Id = asset().Id, Status__c = 'Decommissioned'),
        AccessLevel.USER_MODE
      );
    }

    Assert.areEqual(
      'This asset is decommissioned and can\'t return to service.',
      statusChangeError(
        FieldOpsTestData.GROUP_OPERATIONS_MANAGER,
        'Operational'
      ),
      'AST status model: Decommissioned is final'
    );
  }

  @IsTest
  static void systemFieldsAreReadOnlyForUsers() {
    System.runAs(userOf(FieldOpsTestData.GROUP_OPERATIONS_MANAGER)) {
      Map<String, Schema.SObjectField> fields = Schema.SObjectType.Equipment__c.fields.getMap();
      for (
        String systemField : new List<String>{
          'Asset_Number__c',
          'Serial_Key__c',
          'Warranty_Status__c',
          'Last_Service_Date__c',
          'Next_Planned_Date__c'
        }
      ) {
        Assert.isFalse(
          fields.get(systemField).getDescribe().isUpdateable(),
          systemField + ' is set by the system'
        );
      }
    }
  }

  @IsTest
  static void nobodyButAdministratorsDeletesEquipment() {
    for (
      String accessGroup : new List<String>{
        FieldOpsTestData.GROUP_OPERATIONS_MANAGER,
        FieldOpsTestData.GROUP_SERVICE_COORDINATOR
      }
    ) {
      Assert.isFalse(canDelete(accessGroup), 'SP-001: ' + accessGroup);
    }
  }

  private static Boolean canDelete(String accessGroup) {
    Boolean deletable;
    System.runAs(userOf(accessGroup)) {
      deletable = Schema.SObjectType.Equipment__c.isDeletable();
    }
    return deletable;
  }
}
