/**
 * Tests the unique serial number per manufacturer (FR-AST-002.2, VR-AST-005).
 */
@IsTest
private class EquipmentServiceTest {
  private static final String DUPLICATE = 'Another asset from this manufacturer already has this serial number.';
  private static Id cachedPropertyId;

  @TestSetup
  static void setup() {
    Account customer = FieldOpsTestData.createCustomerWithPrimary(
      'Al Noor Towers LLC'
    );
    FieldOpsTestData.createProperty(customer.Id, 'Marina Heights Tower');
  }

  private static Id propertyId() {
    if (cachedPropertyId == null) {
      cachedPropertyId = [SELECT Id FROM Property__c WITH SYSTEM_MODE LIMIT 1]
      .Id;
    }
    return cachedPropertyId;
  }

  private static Equipment__c withSerial(
    String name,
    String manufacturer,
    String serialNumber
  ) {
    Equipment__c asset = FieldOpsTestData.newEquipment(propertyId(), name);
    asset.Manufacturer__c = manufacturer;
    asset.Serial_Number__c = serialNumber;
    return asset;
  }

  /** The first error message of a save, or '' when it succeeded. */
  private static String saveError(Database.SaveResult result) {
    return result.isSuccess() ? '' : result.getErrors()[0].getMessage();
  }

  @IsTest
  static void serialKeyIsTrimmedUpperCaseManufacturerAndSerial() {
    Equipment__c asset = withSerial('Chiller 1', ' Carrier ', 'sn-1001 ');
    Database.insert(asset, AccessLevel.SYSTEM_MODE);

    Assert.areEqual(
      'CARRIER:SN-1001',
      [
        SELECT Serial_Key__c
        FROM Equipment__c
        WHERE Id = :asset.Id
        WITH SYSTEM_MODE
      ]
      .Serial_Key__c
    );
  }

  @IsTest
  static void sameSerialOfSameManufacturerIsBlockedWhateverTheCase() {
    Database.insert(
      withSerial('Chiller 1', 'Carrier', 'SN-1001'),
      AccessLevel.SYSTEM_MODE
    );

    Database.SaveResult result = Database.insert(
      withSerial('Chiller 2', 'carrier', 'sn-1001'),
      false,
      AccessLevel.SYSTEM_MODE
    );

    Assert.areEqual(DUPLICATE, saveError(result), 'VR-AST-005');
  }

  @IsTest
  static void sameSerialOfAnotherManufacturerIsAllowed() {
    Database.insert(
      withSerial('Chiller 1', 'Carrier', 'SN-1001'),
      AccessLevel.SYSTEM_MODE
    );

    Database.SaveResult result = Database.insert(
      withSerial('Pump 1', 'Grundfos', 'SN-1001'),
      false,
      AccessLevel.SYSTEM_MODE
    );

    Assert.areEqual('', saveError(result), 'FR-AST-002.2');
  }

  @IsTest
  static void assetsWithoutSerialNumberAreNotCompared() {
    List<Equipment__c> assets = new List<Equipment__c>{
      withSerial('Fan 1', 'Carrier', null),
      withSerial('Fan 2', 'Carrier', ' ')
    };
    Database.insert(assets, AccessLevel.SYSTEM_MODE);

    Assert.areEqual(
      2,
      [
        SELECT COUNT()
        FROM Equipment__c
        WHERE Serial_Key__c = NULL
        WITH SYSTEM_MODE
      ]
    );
  }

  @IsTest
  static void duplicateSerialsInOneSaveAreBlocked() {
    List<Database.SaveResult> results = Database.insert(
      new List<Equipment__c>{
        withSerial('Chiller 1', 'Carrier', 'SN-1001'),
        withSerial('Chiller 2', 'Carrier', 'SN-1001')
      },
      false,
      AccessLevel.SYSTEM_MODE
    );

    Assert.areEqual('', saveError(results[0]), 'The first one is kept');
    Assert.areEqual(DUPLICATE, saveError(results[1]), 'VR-AST-005');
  }

  @IsTest
  static void changingTheSerialToAnExistingOneIsBlocked() {
    Database.insert(
      withSerial('Chiller 1', 'Carrier', 'SN-1001'),
      AccessLevel.SYSTEM_MODE
    );
    Equipment__c second = withSerial('Chiller 2', 'Carrier', 'SN-2002');
    Database.insert(second, AccessLevel.SYSTEM_MODE);

    second.Serial_Number__c = 'SN-1001';
    Database.SaveResult result = Database.update(
      second,
      false,
      AccessLevel.SYSTEM_MODE
    );

    Assert.areEqual(DUPLICATE, saveError(result), 'VR-AST-005');
  }

  @IsTest
  static void savingAnAssetAgainDoesNotClashWithItself() {
    Equipment__c asset = withSerial('Chiller 1', 'Carrier', 'SN-1001');
    Database.insert(asset, AccessLevel.SYSTEM_MODE);

    asset.Model__c = '30XA';
    Database.SaveResult result = Database.update(
      asset,
      false,
      AccessLevel.SYSTEM_MODE
    );

    Assert.areEqual('', saveError(result));
  }

  @IsTest
  static void bulkLoadOf200Assets() {
    List<Equipment__c> assets = new List<Equipment__c>();
    for (Integer i = 0; i < 200; i++) {
      assets.add(withSerial('Fan coil ' + i, 'Daikin', 'FC-' + i));
    }

    Test.startTest();
    Database.insert(assets, AccessLevel.SYSTEM_MODE);
    Test.stopTest();

    Assert.areEqual(
      200,
      [
        SELECT COUNT()
        FROM Equipment__c
        WHERE Serial_Key__c LIKE 'DAIKIN:FC-%'
        WITH SYSTEM_MODE
      ],
      'NFR-004 bulk processing'
    );
  }

  @IsTest
  static void serialKeyNeedsASerialNumber() {
    Assert.isNull(EquipmentService.serialKey('Carrier', null));
    Assert.isNull(EquipmentService.serialKey('Carrier', '  '));
    Assert.areEqual(':SN-1', EquipmentService.serialKey(null, 'sn-1'));
  }
}
