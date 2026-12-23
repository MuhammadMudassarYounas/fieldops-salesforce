@IsTest
private class FieldOpsLoggerTest {
  private static List<Application_Log__c> savedLogs() {
    return [
      SELECT
        Severity__c,
        Source__c,
        Message__c,
        Stack_Trace__c,
        Record_Id__c,
        User__c
      FROM Application_Log__c
      WITH SYSTEM_MODE
      ORDER BY Name
    ];
  }

  @IsTest
  static void errorWithExceptionIsSavedAsApplicationLog() {
    Id recordId = UserInfo.getUserId();
    Test.startTest();
    try {
      Integer zero = 0;
      Integer result = 1 / zero;
      Assert.fail('Expected a MathException, got ' + result);
    } catch (MathException ex) {
      FieldOpsLogger.error('FieldOpsLoggerTest.error', ex, recordId);
    }
    Test.stopTest();

    List<Application_Log__c> logs = savedLogs();
    Assert.areEqual(1, logs.size(), 'One log should be saved');
    Assert.areEqual('Error', logs[0].Severity__c, 'Severity');
    Assert.areEqual('FieldOpsLoggerTest.error', logs[0].Source__c, 'Source');
    Assert.isTrue(
      logs[0].Message__c.startsWith('System.MathException'),
      'Message includes exception type'
    );
    Assert.isNotNull(logs[0].Stack_Trace__c, 'Stack trace is stored');
    Assert.areEqual(
      String.valueOf(recordId),
      logs[0].Record_Id__c,
      'Record ID'
    );
    Assert.areEqual(UserInfo.getUserId(), logs[0].User__c, 'User');
  }

  @IsTest
  static void errorWithoutRecordUsesNullRecordId() {
    Test.startTest();
    FieldOpsLogger.error('Source', new DmlException('Boom'));
    Test.stopTest();

    Application_Log__c log = savedLogs()[0];
    Assert.isNull(log.Record_Id__c, 'No record ID');
    Assert.areEqual('System.DmlException: Boom', log.Message__c, 'Message');
  }

  @IsTest
  static void messagesAreSavedWithTheirSeverity() {
    Test.startTest();
    FieldOpsLogger.error('A', 'Error message', null);
    FieldOpsLogger.warn('B', 'Warning message', null);
    FieldOpsLogger.info('C', 'Info message', null);
    Test.stopTest();

    Map<String, String> severityBySource = new Map<String, String>();
    for (Application_Log__c log : savedLogs()) {
      severityBySource.put(log.Source__c, log.Severity__c);
    }
    Assert.areEqual('Error', severityBySource.get('A'), 'Error severity');
    Assert.areEqual('Warning', severityBySource.get('B'), 'Warning severity');
    Assert.areEqual('Info', severityBySource.get('C'), 'Info severity');
  }

  @IsTest
  static void logSurvivesRollbackOfTheCallingTransaction() {
    Test.startTest();
    Savepoint sp = Database.setSavepoint();
    FieldOpsLogger.error('Rollback', 'Logged before rollback', null);
    Database.rollback(sp);
    Test.stopTest();

    Assert.areEqual(
      1,
      savedLogs().size(),
      'Publish Immediately keeps the log after a rollback'
    );
  }

  @IsTest
  static void flowCanWriteLogs() {
    FieldOpsLogger.FlowLogRequest request = new FieldOpsLogger.FlowLogRequest();
    request.severity = 'warning';
    request.source = 'Request_Approval_Flow';
    request.message = 'Fault message';
    request.recordId = UserInfo.getUserId();

    Test.startTest();
    FieldOpsLogger.logFromFlow(
      new List<FieldOpsLogger.FlowLogRequest>{ request }
    );
    Test.stopTest();

    Application_Log__c log = savedLogs()[0];
    Assert.areEqual('Warning', log.Severity__c, 'Severity is normalised');
    Assert.areEqual('Request_Approval_Flow', log.Source__c, 'Source');
  }

  @IsTest
  static void unknownSeverityBecomesError() {
    Assert.areEqual(
      'Error',
      FieldOpsLogger.normaliseSeverity('Fatal'),
      'Unknown severity'
    );
    Assert.areEqual(
      'Error',
      FieldOpsLogger.normaliseSeverity(null),
      'Missing severity'
    );
    Assert.areEqual(
      'Info',
      FieldOpsLogger.normaliseSeverity('INFO'),
      'Case-insensitive'
    );
  }

  @IsTest
  static void longTextIsTruncatedToFieldLength() {
    String longSource = 'S'.repeat(300);
    Log_Event__e event = FieldOpsLogger.buildEvent(
      'Error',
      longSource,
      'M',
      null,
      null
    );
    Assert.areEqual(
      255,
      event.Source__c.length(),
      'Source is cut to 255 characters'
    );
  }

  @IsTest
  static void invalidUserIdIsIgnored() {
    Assert.isNull(LogEventTriggerHandler.toUserId('not-an-id'), 'Invalid ID');
    Assert.isNull(LogEventTriggerHandler.toUserId(''), 'Blank');
    Assert.isNull(
      LogEventTriggerHandler.toUserId(
        String.valueOf(
          Application_Log__c.SObjectType.getDescribe().getKeyPrefix() +
          '000000000000AAA'
        )
      ),
      'An ID of another object type'
    );
    Assert.areEqual(
      UserInfo.getUserId(),
      LogEventTriggerHandler.toUserId(UserInfo.getUserId()),
      'Valid user ID'
    );
  }

  @IsTest
  static void bulkEventsAreAllSaved() {
    List<Log_Event__e> events = new List<Log_Event__e>();
    for (Integer i = 0; i < 200; i++) {
      events.add(
        FieldOpsLogger.buildEvent('Info', 'Bulk ' + i, 'Message', null, null)
      );
    }
    Test.startTest();
    EventBus.publish(events);
    Test.stopTest();

    Assert.areEqual(
      200,
      [SELECT COUNT() FROM Application_Log__c WITH SYSTEM_MODE],
      'All 200 events are saved'
    );
  }
}
