/**
 * Saves published Log_Event__e platform events as Application_Log__c records (FR-GEN-061).
 *
 * Platform event triggers run as the Automated Process user, so logs are written in system mode.
 */
public inherited sharing class LogEventTriggerHandler extends TriggerHandler {
  private final List<Log_Event__e> events;

  public LogEventTriggerHandler() {
    this((List<Log_Event__e>) Trigger.new);
  }

  @TestVisible
  private LogEventTriggerHandler(List<Log_Event__e> events) {
    this.events = events;
  }

  protected override void afterInsert() {
    List<Application_Log__c> logs = new List<Application_Log__c>();
    for (Log_Event__e event : events) {
      logs.add(toLog(event));
    }
    // allOrNone = false: one bad entry must not lose the others.
    Database.insert(logs, false, AccessLevel.SYSTEM_MODE);
  }

  @TestVisible
  private static Application_Log__c toLog(Log_Event__e event) {
    return new Application_Log__c(
      Severity__c = event.Severity__c,
      Source__c = event.Source__c,
      Message__c = event.Message__c,
      Stack_Trace__c = event.Stack_Trace__c,
      Record_Id__c = event.Record_Id__c,
      User__c = toUserId(event.User_Id__c)
    );
  }

  /** Returns the ID only when it is a valid User ID, so a bad value never blocks the log. */
  @TestVisible
  private static Id toUserId(String value) {
    if (String.isBlank(value)) {
      return null;
    }
    try {
      Id candidate = Id.valueOf(value);
      return candidate.getSobjectType() == User.SObjectType ? candidate : null;
    } catch (StringException ex) {
      return null;
    }
  }
}
