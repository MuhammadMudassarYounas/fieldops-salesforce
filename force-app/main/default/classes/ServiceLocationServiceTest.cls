/**
 * Tests the service location hierarchy (FR-PRO-004, VR-PRO-002, VR-PRO-003, VR-PRO-005, AC-PRO-002, AC-PRO-003).
 */
@IsTest
private class ServiceLocationServiceTest {
  @TestSetup
  static void setup() {
    Account customer = FieldOpsTestData.createCustomerWithPrimary(
      'Al Noor Towers LLC'
    );
    FieldOpsTestData.createProperty(customer.Id, 'Marina Heights Tower');
    FieldOpsTestData.createProperty(customer.Id, 'Second Tower');
  }

  private static Id propertyId(String name) {
    return [
      SELECT Id
      FROM Property__c
      WHERE Name = :name
      WITH SYSTEM_MODE
    ]
    .Id;
  }

  private static Service_Location__c reload(Id locationId) {
    return [
      SELECT Level__c, Full_Path__c
      FROM Service_Location__c
      WHERE Id = :locationId
      WITH SYSTEM_MODE
    ];
  }

  private static String saveError(Database.SaveResult result) {
    return result.isSuccess() ? '' : result.getErrors()[0].getMessage();
  }

  @IsTest
  static void threeLevelHierarchyIsSavedWithFullPath() {
    Id tower = propertyId('Marina Heights Tower');

    Test.startTest();
    Service_Location__c building = FieldOpsTestData.createLocation(
      tower,
      'Tower B',
      null
    );
    Service_Location__c floor = FieldOpsTestData.createLocation(
      tower,
      'Floor 12',
      building.Id
    );
    Service_Location__c unit = FieldOpsTestData.createLocation(
      tower,
      'Unit 1204',
      floor.Id
    );
    Test.stopTest();

    Service_Location__c saved = reload(unit.Id);
    Assert.areEqual(3, saved.Level__c, 'AC-PRO-002: unit is level 3');
    Assert.areEqual(
      'Tower B › Floor 12 › Unit 1204',
      saved.Full_Path__c,
      'FR-PRO-004.2 full path'
    );
  }

  @IsTest
  static void fourthLevelIsBlocked() {
    Id tower = propertyId('Marina Heights Tower');
    Service_Location__c building = FieldOpsTestData.createLocation(
      tower,
      'Tower B',
      null
    );
    Service_Location__c floor = FieldOpsTestData.createLocation(
      tower,
      'Floor 12',
      building.Id
    );
    Service_Location__c unit = FieldOpsTestData.createLocation(
      tower,
      'Unit 1204',
      floor.Id
    );

    Test.startTest();
    Database.SaveResult result = Database.insert(
      FieldOpsTestData.newLocation(tower, 'Room 1', unit.Id),
      false,
      AccessLevel.SYSTEM_MODE
    );
    Test.stopTest();

    Assert.areEqual(
      'Locations can be nested up to three levels deep.',
      saveError(result),
      'AC-PRO-003'
    );
  }

  @IsTest
  static void parentMustBeInTheSameProperty() {
    Service_Location__c otherBuilding = FieldOpsTestData.createLocation(
      propertyId('Second Tower'),
      'Annex',
      null
    );

    Test.startTest();
    Database.SaveResult result = Database.insert(
      FieldOpsTestData.newLocation(
        propertyId('Marina Heights Tower'),
        'Floor 1',
        otherBuilding.Id
      ),
      false,
      AccessLevel.SYSTEM_MODE
    );
    Test.stopTest();

    Assert.isFalse(result.isSuccess(), 'VR-PRO-002 must block the save');
  }

  @IsTest
  static void locationCannotBeItsOwnParent() {
    Service_Location__c building = FieldOpsTestData.createLocation(
      propertyId('Marina Heights Tower'),
      'Tower B',
      null
    );

    Test.startTest();
    building.Parent_Location__c = building.Id;
    Database.SaveResult result = Database.update(
      building,
      false,
      AccessLevel.SYSTEM_MODE
    );
    Test.stopTest();

    Assert.isFalse(result.isSuccess(), 'A loop in the hierarchy is blocked');
  }

  @IsTest
  static void movingABranchTooDeepIsBlocked() {
    Id tower = propertyId('Marina Heights Tower');
    Service_Location__c towerA = FieldOpsTestData.createLocation(
      tower,
      'Tower A',
      null
    );
    Service_Location__c floorA = FieldOpsTestData.createLocation(
      tower,
      'Floor 1',
      towerA.Id
    );
    Service_Location__c towerB = FieldOpsTestData.createLocation(
      tower,
      'Tower B',
      null
    );
    FieldOpsTestData.createLocation(tower, 'Floor 2', towerB.Id);

    Test.startTest();
    // Tower B (with a floor) under Floor 1 would put Floor 2 at level 4.
    towerB.Parent_Location__c = floorA.Id;
    Database.SaveResult result = Database.update(
      towerB,
      false,
      AccessLevel.SYSTEM_MODE
    );
    Test.stopTest();

    Assert.areEqual(
      System.Label.FO360_Error_Location_Too_Deep,
      saveError(result)
    );
  }

  @IsTest
  static void movingABranchWithinThreeLevelsIsAllowed() {
    Id tower = propertyId('Marina Heights Tower');
    Service_Location__c towerA = FieldOpsTestData.createLocation(
      tower,
      'Tower A',
      null
    );
    Service_Location__c floor = FieldOpsTestData.createLocation(
      tower,
      'Floor 3',
      null
    );
    Service_Location__c unit = FieldOpsTestData.createLocation(
      tower,
      'Unit 301',
      floor.Id
    );

    Test.startTest();
    floor.Parent_Location__c = towerA.Id;
    Database.SaveResult result = Database.update(
      floor,
      false,
      AccessLevel.SYSTEM_MODE
    );
    Test.stopTest();

    Assert.isTrue(result.isSuccess(), saveError(result));
    Assert.areEqual(3, reload(unit.Id).Level__c);
  }

  @IsTest
  static void locationWithChildrenCannotBeDeleted() {
    Id tower = propertyId('Marina Heights Tower');
    Service_Location__c building = FieldOpsTestData.createLocation(
      tower,
      'Tower B',
      null
    );
    Service_Location__c floor = FieldOpsTestData.createLocation(
      tower,
      'Floor 12',
      building.Id
    );

    Test.startTest();
    Database.DeleteResult parentResult = Database.delete(
      building,
      false,
      AccessLevel.SYSTEM_MODE
    );
    Database.DeleteResult leafResult = Database.delete(
      floor,
      false,
      AccessLevel.SYSTEM_MODE
    );
    Test.stopTest();

    Assert.isFalse(parentResult.isSuccess(), 'Parent with children is kept');
    Assert.areEqual(
      System.Label.FO360_Error_Location_Has_Children,
      parentResult.getErrors()[0].getMessage()
    );
    Assert.isTrue(leafResult.isSuccess(), 'A location without children can go');
  }

  @IsTest
  static void bulkLoadOf200Locations() {
    Id tower = propertyId('Marina Heights Tower');
    Service_Location__c building = FieldOpsTestData.createLocation(
      tower,
      'Tower B',
      null
    );
    List<Service_Location__c> floors = new List<Service_Location__c>();
    for (Integer i = 1; i <= 200; i++) {
      floors.add(
        FieldOpsTestData.newLocation(tower, 'Floor ' + i, building.Id)
      );
    }

    Test.startTest();
    Database.insert(floors, AccessLevel.SYSTEM_MODE);
    for (Service_Location__c floor : floors) {
      floor.Parent_Location__c = null;
    }
    Database.update(floors, AccessLevel.SYSTEM_MODE);
    Test.stopTest();

    Assert.areEqual(
      201,
      [
        SELECT COUNT()
        FROM Service_Location__c
        WHERE Level__c = 1
        WITH SYSTEM_MODE
      ],
      'All floors moved to the top level in one bulk update'
    );
  }

  @IsTest
  static void depthBelowCountsChildrenAndGrandchildren() {
    Id tower = propertyId('Marina Heights Tower');
    Service_Location__c building = FieldOpsTestData.createLocation(
      tower,
      'Tower B',
      null
    );
    Service_Location__c floor = FieldOpsTestData.createLocation(
      tower,
      'Floor 12',
      building.Id
    );
    Service_Location__c unit = FieldOpsTestData.createLocation(
      tower,
      'Unit 1204',
      floor.Id
    );

    Map<Id, Integer> depth = ServiceLocationService.depthBelow(
      new Set<Id>{ building.Id, floor.Id, unit.Id }
    );

    Assert.areEqual(2, depth.get(building.Id));
    Assert.areEqual(1, depth.get(floor.Id));
    Assert.areEqual(0, depth.get(unit.Id));
  }
}
