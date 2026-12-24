/**
 * Tests equipment numbering, defaults, warranty status and validation rules
 * (FR-AST-001 to FR-AST-004, VR-AST-001 to VR-AST-003, AC-AST-001, AC-AST-002).
 */
@IsTest
private class EquipmentValidationTest {
  @TestSetup
  static void setup() {
    Account customer = FieldOpsTestData.createCustomerWithPrimary(
      'Al Noor Towers LLC'
    );
    Property__c tower = FieldOpsTestData.createProperty(
      customer.Id,
      'Marina Heights Tower'
    );
    FieldOpsTestData.createLocation(tower.Id, 'Roof', null);
    Property__c annex = FieldOpsTestData.createProperty(
      customer.Id,
      'Marina Annex'
    );
    FieldOpsTestData.createLocation(annex.Id, 'Basement', null);
  }

  private static Property__c property(String name) {
    return [
      SELECT Id
      FROM Property__c
      WHERE Name = :name
      WITH SYSTEM_MODE
    ];
  }

  private static Id locationId(String name) {
    return [
      SELECT Id
      FROM Service_Location__c
      WHERE Name = :name
      WITH SYSTEM_MODE
    ]
    .Id;
  }

  private static Equipment__c newAsset(String name) {
    return FieldOpsTestData.newEquipment(
      property('Marina Heights Tower').Id,
      name
    );
  }

  /** The first error message of a save, or '' when it succeeded. */
  private static String saveError(Database.SaveResult result) {
    return result.isSuccess() ? '' : result.getErrors()[0].getMessage();
  }

  private static String insertError(Equipment__c asset) {
    return saveError(Database.insert(asset, false, AccessLevel.SYSTEM_MODE));
  }

  @IsTest
  static void assetGetsAnAssetNumber() {
    Equipment__c asset = FieldOpsTestData.createEquipment(
      property('Marina Heights Tower').Id,
      'Chiller 2 - Roof'
    );

    String assetNumber = [
      SELECT Asset_Number__c
      FROM Equipment__c
      WHERE Id = :asset.Id
      WITH SYSTEM_MODE
    ]
    .Asset_Number__c;
    Assert.isTrue(
      Pattern.matches('AST-\\d{6,}', assetNumber),
      'AC-AST-001: got ' + assetNumber
    );
  }

  @IsTest
  static void newAssetDefaultsToOperationalAndMediumCriticality() {
    Equipment__c asset = new Equipment__c(
      Name = 'Pump 1',
      Property__c = property('Marina Heights Tower').Id,
      Category__c = 'Pumps'
    );
    Database.insert(asset, AccessLevel.SYSTEM_MODE);

    Equipment__c saved = [
      SELECT Status__c, Criticality__c
      FROM Equipment__c
      WHERE Id = :asset.Id
      WITH SYSTEM_MODE
    ];
    Assert.areEqual('Operational', saved.Status__c);
    Assert.areEqual('Medium', saved.Criticality__c);
  }

  @IsTest
  static void warrantyStatusFollowsTheEndDate() {
    Map<String, Date> endDates = new Map<String, Date>{
      'Unknown' => null,
      'Expired' => Date.today().addDays(-1),
      'Expiring' => Date.today().addDays(30),
      'In warranty' => Date.today().addDays(200)
    };
    List<Equipment__c> assets = new List<Equipment__c>();
    for (String expected : endDates.keySet()) {
      Equipment__c asset = newAsset(expected);
      asset.Warranty_End_Date__c = endDates.get(expected);
      assets.add(asset);
    }
    Database.insert(assets, AccessLevel.SYSTEM_MODE);

    for (Equipment__c saved : [
      SELECT Name, Warranty_Status__c
      FROM Equipment__c
      WITH SYSTEM_MODE
    ]) {
      Assert.areEqual(
        saved.Name,
        saved.Warranty_Status__c,
        'FR-AST-004.2, AC-AST-002'
      );
    }
  }

  @IsTest
  static void warrantyEndBeforeStartIsBlocked() {
    Equipment__c asset = newAsset('Chiller 3');
    asset.Warranty_Start_Date__c = Date.today();
    asset.Warranty_End_Date__c = Date.today().addDays(-1);

    Assert.areEqual(
      'Warranty end date can\'t be before the start date.',
      insertError(asset),
      'VR-AST-001'
    );
  }

  @IsTest
  static void installDateInTheFutureIsBlocked() {
    Equipment__c asset = newAsset('Chiller 4');
    asset.Install_Date__c = Date.today().addDays(1);

    Assert.areEqual(
      'Install date can\'t be in the future.',
      insertError(asset),
      'VR-AST-002'
    );
  }

  @IsTest
  static void serviceLocationMustBeInTheAssetsProperty() {
    Equipment__c wrongPlace = newAsset('Chiller 5');
    wrongPlace.Service_Location__c = locationId('Basement');
    Equipment__c rightPlace = newAsset('Chiller 6');
    rightPlace.Service_Location__c = locationId('Roof');

    Assert.areEqual(
      'Choose a service location in this asset\'s property.',
      insertError(wrongPlace),
      'VR-AST-003'
    );
    Assert.areEqual('', insertError(rightPlace), 'FR-AST-003.1');
  }

  @IsTest
  static void newAssetsNeedAnActiveProperty() {
    Property__c annex = property('Marina Annex');
    annex.Status__c = 'Inactive';
    Database.update(annex, AccessLevel.SYSTEM_MODE);

    Assert.areEqual(
      'Choose an active property.',
      insertError(FieldOpsTestData.newEquipment(annex.Id, 'Boiler 1')),
      'FR-AST-003.1'
    );
  }

  @IsTest
  static void existingAssetStaysEditableWhenItsPropertyBecomesInactive() {
    Property__c tower = property('Marina Heights Tower');
    Equipment__c asset = FieldOpsTestData.createEquipment(
      tower.Id,
      'Chiller 7'
    );
    tower.Status__c = 'Inactive';
    Database.update(tower, AccessLevel.SYSTEM_MODE);

    asset.Model__c = '30XA';
    Assert.areEqual(
      '',
      saveError(Database.update(asset, false, AccessLevel.SYSTEM_MODE))
    );
  }

  @IsTest
  static void propertyWithAssetsCannotBeDeleted() {
    Property__c tower = property('Marina Heights Tower');
    FieldOpsTestData.createEquipment(tower.Id, 'Chiller 8');

    Database.DeleteResult result = Database.delete(
      tower,
      false,
      AccessLevel.SYSTEM_MODE
    );

    Assert.isFalse(result.isSuccess(), 'Assets keep their property');
  }
}
