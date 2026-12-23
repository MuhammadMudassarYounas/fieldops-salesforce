@IsTest
private class ApplicationLogPurgeJobTest {
  @IsTest
  static void deletesOnlyLogsOlderThanRetention() {
    FieldOpsSettings.settings = new FieldOps_Setting__mdt(
      Log_Retention_Days__c = 90
    );
    Application_Log__c oldLog = new Application_Log__c(
      Source__c = 'Old',
      Severity__c = 'Info'
    );
    Application_Log__c recentLog = new Application_Log__c(
      Source__c = 'Recent',
      Severity__c = 'Info'
    );
    Database.insert(
      new List<Application_Log__c>{ oldLog, recentLog },
      AccessLevel.SYSTEM_MODE
    );
    Test.setCreatedDate(oldLog.Id, Datetime.now().addDays(-91));
    Test.setCreatedDate(recentLog.Id, Datetime.now().addDays(-89));

    Test.startTest();
    Database.executeBatch(new ApplicationLogPurgeJob());
    Test.stopTest();

    List<Application_Log__c> remaining = [
      SELECT Source__c
      FROM Application_Log__c
      WHERE Source__c IN ('Old', 'Recent')
      WITH SYSTEM_MODE
    ];
    Assert.areEqual(1, remaining.size(), 'Only the recent log remains');
    Assert.areEqual('Recent', remaining[0].Source__c, 'The recent log is kept');
  }

  @IsTest
  static void scheduleDailyCreatesTheScheduledJob() {
    Test.startTest();
    Id jobId = ApplicationLogPurgeJob.scheduleDaily();
    Test.stopTest();

    CronTrigger job = [
      SELECT CronExpression, CronJobDetail.Name
      FROM CronTrigger
      WHERE Id = :jobId
    ];
    Assert.areEqual(
      ApplicationLogPurgeJob.DAILY_AT_2AM,
      job.CronExpression,
      'Runs daily at 02:00'
    );
    Assert.areEqual(
      ApplicationLogPurgeJob.JOB_NAME,
      job.CronJobDetail.Name,
      'Job name'
    );
  }

  @IsTest
  static void scheduledExecutionStartsTheBatch() {
    Test.startTest();
    new ApplicationLogPurgeJob().execute((SchedulableContext) null);
    Test.stopTest();

    Assert.areEqual(
      1,
      [
        SELECT COUNT()
        FROM AsyncApexJob
        WHERE
          JobType = 'BatchApex'
          AND ApexClass.Name = 'ApplicationLogPurgeJob'
      ],
      'The batch is queued by the scheduler'
    );
  }
}
