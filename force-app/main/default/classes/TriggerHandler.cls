/**
 * Base class for every FieldOps 360 trigger handler (NFR-004, NFR-005).
 *
 * Each object has exactly one trigger, which only calls `new XxxTriggerHandler().run()`.
 * The handler overrides the events it needs. Keeping logic out of triggers makes it testable,
 * guarantees one predictable order of execution per object, and lets data loads bypass automation.
 *
 * Usage:
 *   trigger WorkOrderTrigger on Work_Order__c (before insert, after update) {
 *       new WorkOrderTriggerHandler().run();
 *   }
 */
public virtual inherited sharing class TriggerHandler {
  private static final Set<String> BYPASSED_HANDLERS = new Set<String>();

  /** Name used for bypassing; the concrete handler's class name. */
  @TestVisible
  private String handlerName {
    get {
      if (handlerName == null) {
        handlerName = String.valueOf(this).substringBefore(':');
      }
      return handlerName;
    }
    set;
  }

  /** Runs the handler for the current trigger event. Does nothing outside a trigger or when bypassed. */
  public void run() {
    if (!Trigger.isExecuting) {
      return;
    }
    dispatch(Trigger.operationType);
  }

  /** Calls the method for the given trigger event. Separate from run() so tests can call it directly. */
  @TestVisible
  private void dispatch(System.TriggerOperation operation) {
    if (isBypassed(handlerName)) {
      return;
    }
    switch on operation {
      when BEFORE_INSERT {
        beforeInsert();
      }
      when BEFORE_UPDATE {
        beforeUpdate();
      }
      when BEFORE_DELETE {
        beforeDelete();
      }
      when AFTER_INSERT {
        afterInsert();
      }
      when AFTER_UPDATE {
        afterUpdate();
      }
      when AFTER_DELETE {
        afterDelete();
      }
      when AFTER_UNDELETE {
        afterUndelete();
      }
    }
  }

  /** Stops a handler from running, for example during a data migration. */
  public static void bypass(String handlerName) {
    BYPASSED_HANDLERS.add(handlerName);
  }

  /** Lets a bypassed handler run again. */
  public static void clearBypass(String handlerName) {
    BYPASSED_HANDLERS.remove(handlerName);
  }

  /** Lets every bypassed handler run again. */
  public static void clearAllBypasses() {
    BYPASSED_HANDLERS.clear();
  }

  /** True when the handler is currently bypassed. */
  public static Boolean isBypassed(String handlerName) {
    return BYPASSED_HANDLERS.contains(handlerName);
  }

  // Event methods. Handlers override only the ones they need.
  @SuppressWarnings('PMD.EmptyStatementBlock')
  protected virtual void beforeInsert() {
  }
  @SuppressWarnings('PMD.EmptyStatementBlock')
  protected virtual void beforeUpdate() {
  }
  @SuppressWarnings('PMD.EmptyStatementBlock')
  protected virtual void beforeDelete() {
  }
  @SuppressWarnings('PMD.EmptyStatementBlock')
  protected virtual void afterInsert() {
  }
  @SuppressWarnings('PMD.EmptyStatementBlock')
  protected virtual void afterUpdate() {
  }
  @SuppressWarnings('PMD.EmptyStatementBlock')
  protected virtual void afterDelete() {
  }
  @SuppressWarnings('PMD.EmptyStatementBlock')
  protected virtual void afterUndelete() {
  }
}
