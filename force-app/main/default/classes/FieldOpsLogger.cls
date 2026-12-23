/**
 * Writes application logs for the support team (FR-GEN-061, NFR-003).
 *
 * Logs are published as Log_Event__e platform events with "Publish Immediately", so a log survives
 * even when the transaction that wrote it fails and rolls back. LogEventTrigger then saves each event
 * as an Application_Log__c record.
 *
 * Apex:  FieldOpsLogger.error('WorkOrderService.close', ex, workOrder.Id);
 * Flow:  use the "FieldOps 360: Write Log" action on a fault path.
 */
public inherited sharing class FieldOpsLogger {
  @TestVisible
  private static final String SEVERITY_ERROR = 'Error';
  @TestVisible
  private static final String SEVERITY_WARNING = 'Warning';
  @TestVisible
  private static final String SEVERITY_INFO = 'Info';

  private static final Integer MAX_TEXT = 255;
  private static final Integer MAX_LONG_TEXT = 32768;

  /** Logs an exception. */
  public static void error(String source, Exception ex) {
    error(source, ex, null);
  }

  /** Logs an exception about a specific record. */
  public static void error(String source, Exception ex, Id recordId) {
    publish(
      SEVERITY_ERROR,
      source,
      ex.getTypeName() + ': ' + ex.getMessage(),
      ex.getStackTraceString(),
      recordId
    );
  }

  /** Logs an error message. */
  public static void error(String source, String message, Id recordId) {
    publish(SEVERITY_ERROR, source, message, null, recordId);
  }

  /** Logs a warning: something unexpected that did not stop the process. */
  public static void warn(String source, String message, Id recordId) {
    publish(SEVERITY_WARNING, source, message, null, recordId);
  }

  /** Logs information, for example the result of a scheduled job. */
  public static void info(String source, String message, Id recordId) {
    publish(SEVERITY_INFO, source, message, null, recordId);
  }

  /** One log entry sent from a Flow. */
  public class FlowLogRequest {
    @InvocableVariable(
      label='Severity'
      description='Error, Warning or Info'
      required=true
    )
    public String severity;
    @InvocableVariable(
      label='Source'
      description='Flow name and element'
      required=true
    )
    public String source;
    @InvocableVariable(
      label='Message'
      description='What went wrong, for example {!$Flow.FaultMessage}'
      required=true
    )
    public String message;
    @InvocableVariable(label='Record ID' description='Record being processed')
    public Id recordId;
  }

  /** Lets Flows write logs, typically from a fault path. */
  @InvocableMethod(
    label='FieldOps 360: Write Log'
    description='Writes an Application Log entry. Use on Flow fault paths (FR-GEN-061).'
    category='FieldOps 360'
  )
  public static void logFromFlow(List<FlowLogRequest> requests) {
    List<Log_Event__e> events = new List<Log_Event__e>();
    for (FlowLogRequest request : requests) {
      events.add(
        buildEvent(
          normaliseSeverity(request.severity),
          request.source,
          request.message,
          null,
          request.recordId
        )
      );
    }
    publishEvents(events);
  }

  private static void publish(
    String severity,
    String source,
    String message,
    String stackTrace,
    Id recordId
  ) {
    publishEvents(
      new List<Log_Event__e>{
        buildEvent(severity, source, message, stackTrace, recordId)
      }
    );
  }

  @TestVisible
  private static Log_Event__e buildEvent(
    String severity,
    String source,
    String message,
    String stackTrace,
    Id recordId
  ) {
    return new Log_Event__e(
      Severity__c = severity,
      Source__c = source?.left(MAX_TEXT),
      Message__c = message?.left(MAX_LONG_TEXT),
      Stack_Trace__c = stackTrace?.left(MAX_LONG_TEXT),
      Record_Id__c = recordId,
      User_Id__c = UserInfo.getUserId()
    );
  }

  @TestVisible
  private static String normaliseSeverity(String severity) {
    for (
      String allowed : new List<String>{
        SEVERITY_ERROR,
        SEVERITY_WARNING,
        SEVERITY_INFO
      }
    ) {
      if (allowed.equalsIgnoreCase(severity)) {
        return allowed;
      }
    }
    return SEVERITY_ERROR;
  }

  private static void publishEvents(List<Log_Event__e> events) {
    for (Database.SaveResult result : EventBus.publish(events)) {
      if (!result.isSuccess()) {
        // Logging must never break the business process. The debug log is the last resort.
        System.debug(
          LoggingLevel.ERROR,
          'FieldOpsLogger could not publish a log: ' + result.getErrors()
        );
      }
    }
  }
}
