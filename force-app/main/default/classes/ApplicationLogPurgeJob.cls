/**
 * Deletes Application_Log__c records older than the retention period (FR-GEN-061).
 *
 * Retention comes from FieldOps_Setting__mdt.Log_Retention_Days__c (default 90 days).
 * Schedule once per org, after deployment:  ApplicationLogPurgeJob.scheduleDaily();
 *
 * Runs without sharing: housekeeping must reach every log, whoever scheduled the job.
 */
public without sharing class ApplicationLogPurgeJob implements Database.Batchable<SObject>, Schedulable {
  @TestVisible
  private static final String JOB_NAME = 'FieldOps 360 - Application log purge';
  /** Every day at 02:00. */
  @TestVisible
  private static final String DAILY_AT_2AM = '0 0 2 * * ?';
  private static final Integer BATCH_SIZE = 2000;

  public Database.QueryLocator start(Database.BatchableContext context) {
    Datetime cutoff = Datetime.now()
      .addDays(-FieldOpsSettings.logRetentionDays());
    return Database.getQueryLocator(
      [
        SELECT Id
        FROM Application_Log__c
        WHERE CreatedDate < :cutoff
        WITH SYSTEM_MODE
      ]
    );
  }

  public void execute(
    Database.BatchableContext context,
    List<Application_Log__c> scope
  ) {
    Database.delete(scope, false, AccessLevel.SYSTEM_MODE);
  }

  public void finish(Database.BatchableContext context) {
    FieldOpsLogger.info(
      'ApplicationLogPurgeJob.finish',
      'Application log purge completed.',
      null
    );
  }

  public void execute(SchedulableContext context) {
    Database.executeBatch(new ApplicationLogPurgeJob(), BATCH_SIZE);
  }

  /**
   * Schedules the daily purge and returns the scheduled job ID. Safe to call again: when the job
   * is already scheduled, the existing job's ID is returned and nothing new is scheduled.
   */
  public static Id scheduleDaily() {
    List<CronTrigger> existing = [
      SELECT Id
      FROM CronTrigger
      WHERE CronJobDetail.Name = :JOB_NAME
      WITH SYSTEM_MODE
      LIMIT 1
    ];
    if (!existing.isEmpty()) {
      return existing[0].Id;
    }
    return System.schedule(
      JOB_NAME,
      DAILY_AT_2AM,
      new ApplicationLogPurgeJob()
    );
  }
}
