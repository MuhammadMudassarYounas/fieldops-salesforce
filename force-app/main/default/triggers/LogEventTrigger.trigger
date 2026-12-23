/**
 * Saves log events as Application Log records. Logic lives in LogEventTriggerHandler.
 */
trigger LogEventTrigger on Log_Event__e(after insert) {
  new LogEventTriggerHandler().run();
}
