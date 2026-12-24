/**
 * Tests what MaintenanceRequestService sets on save (FR-REQ-001.2 to FR-REQ-001.4, FR-REQ-002.1,
 * FR-REQ-004.1, AC-REQ-007) and the status model table.
 */
@IsTest
private class MaintenanceRequestServiceTest {
  @TestSetup
  static void setup() {
    Account customer = FieldOpsTestData.createCustomerWithPrimary(
      'Al Noor Towers LLC'
    );
    FieldOpsTestData.createRequester(customer.Id, 'Saleh Requester');
    Property__c tower = FieldOpsTestData.createProperty(
      customer.Id,
      'Marina Heights Tower'
    );
    Service_Location__c roof = FieldOpsTestData.createLocation(
      tower.Id,
      'Roof',
      null
    );
    Equipment__c chiller = FieldOpsTestData.newEquipment(tower.Id, 'Chiller 1');
    chiller.Service_Location__c = roof.Id;
    chiller.Criticality__c = 'High';
    Database.insert(chiller, AccessLevel.SYSTEM_MODE);
  }

  private static Property__c tower() {
    return [
      SELECT Id, Customer__c
      FROM Property__c
      WHERE Name = 'Marina Heights Tower'
      WITH SYSTEM_MODE
    ];
  }

  private static Id requesterId() {
    return [
      SELECT Id
      FROM Contact
      WHERE LastName = 'Saleh Requester'
      WITH SYSTEM_MODE
    ]
    .Id;
  }

  private static Equipment__c chiller() {
    return [
      SELECT Id, Property__c, Service_Location__c
      FROM Equipment__c
      WHERE Name = 'Chiller 1'
      WITH SYSTEM_MODE
    ];
  }

  private static Maintenance_Request__c reload(Id requestId) {
    return [
      SELECT
        Name,
        Status__c,
        Received_At__c,
        Customer__c,
        Property__c,
        Service_Location__c,
        Priority__c
      FROM Maintenance_Request__c
      WHERE Id = :requestId
      WITH SYSTEM_MODE
    ];
  }

  @IsTest
  static void newRequestGetsANumberAndStartsAsNew() {
    Maintenance_Request__c request = FieldOpsTestData.newRequest(
      tower().Id,
      requesterId(),
      'No cooling on floor 12'
    );
    request.Status__c = 'Approved';
    Database.insert(request, AccessLevel.SYSTEM_MODE);

    Maintenance_Request__c saved = reload(request.Id);
    Assert.isTrue(
      Pattern.matches('REQ-\\d{6,}', saved.Name),
      'FR-REQ-002.1: got ' + saved.Name
    );
    Assert.areEqual('New', saved.Status__c, 'Every request starts as New');
  }

  @IsTest
  static void receivedAtDefaultsToNow() {
    Datetime before = Datetime.now().addSeconds(-1);
    Maintenance_Request__c request = FieldOpsTestData.newRequest(
      tower().Id,
      requesterId(),
      'Leak in the lobby'
    );
    request.Received_At__c = null;
    Database.insert(request, AccessLevel.SYSTEM_MODE);

    Datetime received = reload(request.Id).Received_At__c;
    Assert.isTrue(received >= before, 'FR-REQ-001.4: got ' + received);
  }

  @IsTest
  static void customerIsAlwaysThePropertysCustomer() {
    Account otherCustomer = FieldOpsTestData.createCustomer('Gulf Horizon');
    Maintenance_Request__c request = FieldOpsTestData.newRequest(
      tower().Id,
      requesterId(),
      'Door lock broken'
    );
    request.Customer__c = otherCustomer.Id;
    Database.insert(request, AccessLevel.SYSTEM_MODE);

    Assert.areEqual(
      tower().Customer__c,
      reload(request.Id).Customer__c,
      'FR-REQ-001.2'
    );
  }

  @IsTest
  static void assetFillsPropertyLocationAndPriority() {
    Equipment__c asset = chiller();
    Maintenance_Request__c request = FieldOpsTestData.newRequest(
      null,
      requesterId(),
      'Chiller 1 tripping'
    );
    request.Equipment__c = asset.Id;
    request.Priority__c = null;
    Database.insert(request, AccessLevel.SYSTEM_MODE);

    Maintenance_Request__c saved = reload(request.Id);
    Assert.areEqual(asset.Property__c, saved.Property__c, 'FR-REQ-001.3');
    Assert.areEqual(
      asset.Service_Location__c,
      saved.Service_Location__c,
      'FR-REQ-001.3'
    );
    Assert.areEqual('High', saved.Priority__c, 'FR-REQ-004.1');
    Assert.areEqual(tower().Customer__c, saved.Customer__c);
  }

  @IsTest
  static void priorityChosenByTheUserIsKept() {
    Maintenance_Request__c request = FieldOpsTestData.newRequest(
      tower().Id,
      requesterId(),
      'Chiller 1 noisy'
    );
    request.Equipment__c = chiller().Id;
    request.Priority__c = 'Low';
    Database.insert(request, AccessLevel.SYSTEM_MODE);

    Assert.areEqual('Low', reload(request.Id).Priority__c, 'FR-REQ-004.1');
  }

  @IsTest
  static void choosingAnAssetLaterFillsItsLocation() {
    Maintenance_Request__c request = FieldOpsTestData.createRequest(
      tower().Id,
      requesterId(),
      'Noise on the roof'
    );

    request.Equipment__c = chiller().Id;
    Database.update(request, AccessLevel.SYSTEM_MODE);

    Assert.areEqual(
      chiller().Service_Location__c,
      reload(request.Id).Service_Location__c,
      'FR-REQ-001.3'
    );
  }

  @IsTest
  static void fiftyImportedRequestsGetUniqueNumbers() {
    Id towerId = tower().Id;
    Id requester = requesterId();
    List<Maintenance_Request__c> requests = new List<Maintenance_Request__c>();
    for (Integer i = 0; i < 50; i++) {
      requests.add(
        FieldOpsTestData.newRequest(towerId, requester, 'Import ' + i)
      );
    }

    Test.startTest();
    Database.insert(requests, AccessLevel.SYSTEM_MODE);
    Test.stopTest();

    Set<String> numbers = new Set<String>();
    for (Maintenance_Request__c saved : [
      SELECT Name
      FROM Maintenance_Request__c
      WITH SYSTEM_MODE
    ]) {
      numbers.add(saved.Name);
    }
    Assert.areEqual(50, numbers.size(), 'AC-REQ-007');
  }

  @IsTest
  static void bulkLoadOf200RequestsWithAssets() {
    Id assetId = chiller().Id;
    Id requester = requesterId();
    List<Maintenance_Request__c> requests = new List<Maintenance_Request__c>();
    for (Integer i = 0; i < 200; i++) {
      Maintenance_Request__c request = FieldOpsTestData.newRequest(
        null,
        requester,
        'Bulk ' + i
      );
      request.Equipment__c = assetId;
      requests.add(request);
    }

    Test.startTest();
    Database.insert(requests, AccessLevel.SYSTEM_MODE);
    Test.stopTest();

    Assert.areEqual(
      200,
      [
        SELECT COUNT()
        FROM Maintenance_Request__c
        WHERE Property__c != NULL AND Customer__c != NULL
        WITH SYSTEM_MODE
      ],
      'NFR-004 bulk processing'
    );
  }

  @IsTest
  static void statusModelAllowsOnlyItsTransitions() {
    Assert.isTrue(MaintenanceRequestService.isAllowed('New', 'Under Review'));
    Assert.isTrue(
      MaintenanceRequestService.isAllowed('Under Review', 'Approved')
    );
    Assert.isTrue(
      MaintenanceRequestService.isAllowed('Resolved', 'In Progress'),
      'Reopen'
    );
    Assert.isFalse(MaintenanceRequestService.isAllowed('New', 'Approved'));
    Assert.isFalse(
      MaintenanceRequestService.isAllowed('Pending Information', 'Approved')
    );
    for (
      String terminal : new List<String>{ 'Closed', 'Rejected', 'Cancelled' }
    ) {
      Assert.isFalse(
        MaintenanceRequestService.isAllowed(terminal, 'In Progress'),
        terminal + ' is final'
      );
    }
  }
}
