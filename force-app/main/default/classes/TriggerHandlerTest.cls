@IsTest
private class TriggerHandlerTest {
  /** Records which event methods were called. */
  private class RecordingHandler extends TriggerHandler {
    public List<String> calls = new List<String>();
    protected override void beforeInsert() {
      calls.add('beforeInsert');
    }
    protected override void beforeUpdate() {
      calls.add('beforeUpdate');
    }
    protected override void beforeDelete() {
      calls.add('beforeDelete');
    }
    protected override void afterInsert() {
      calls.add('afterInsert');
    }
    protected override void afterUpdate() {
      calls.add('afterUpdate');
    }
    protected override void afterDelete() {
      calls.add('afterDelete');
    }
    protected override void afterUndelete() {
      calls.add('afterUndelete');
    }
  }

  /** Uses only the default (empty) event methods. */
  private class EmptyHandler extends TriggerHandler {
  }

  @IsTest
  static void dispatchCallsTheMatchingEventMethod() {
    Map<System.TriggerOperation, String> expected = new Map<System.TriggerOperation, String>{
      System.TriggerOperation.BEFORE_INSERT => 'beforeInsert',
      System.TriggerOperation.BEFORE_UPDATE => 'beforeUpdate',
      System.TriggerOperation.BEFORE_DELETE => 'beforeDelete',
      System.TriggerOperation.AFTER_INSERT => 'afterInsert',
      System.TriggerOperation.AFTER_UPDATE => 'afterUpdate',
      System.TriggerOperation.AFTER_DELETE => 'afterDelete',
      System.TriggerOperation.AFTER_UNDELETE => 'afterUndelete'
    };
    for (System.TriggerOperation operation : System.TriggerOperation.values()) {
      RecordingHandler handler = new RecordingHandler();
      handler.dispatch(operation);
      Assert.areEqual(
        new List<String>{ expected.get(operation) },
        handler.calls,
        'Operation ' + operation + ' must call only its own event method'
      );
    }
  }

  @IsTest
  static void bypassedHandlerDoesNothing() {
    RecordingHandler handler = new RecordingHandler();
    TriggerHandler.bypass(handler.handlerName);

    handler.dispatch(System.TriggerOperation.BEFORE_INSERT);

    Assert.isTrue(
      TriggerHandler.isBypassed(handler.handlerName),
      'Handler should be bypassed'
    );
    Assert.isTrue(handler.calls.isEmpty(), 'A bypassed handler must not run');
  }

  @IsTest
  static void clearBypassLetsHandlerRunAgain() {
    RecordingHandler handler = new RecordingHandler();
    TriggerHandler.bypass(handler.handlerName);
    TriggerHandler.clearBypass(handler.handlerName);

    handler.dispatch(System.TriggerOperation.AFTER_UPDATE);

    Assert.areEqual(
      new List<String>{ 'afterUpdate' },
      handler.calls,
      'Handler should run after clearing bypass'
    );
  }

  @IsTest
  static void clearAllBypassesClearsEveryHandler() {
    TriggerHandler.bypass('A');
    TriggerHandler.bypass('B');

    TriggerHandler.clearAllBypasses();

    Assert.isFalse(
      TriggerHandler.isBypassed('A'),
      'A should no longer be bypassed'
    );
    Assert.isFalse(
      TriggerHandler.isBypassed('B'),
      'B should no longer be bypassed'
    );
  }

  @IsTest
  static void handlerNameIsTheConcreteClassName() {
    String name = new RecordingHandler().handlerName;
    Assert.isTrue(
      name.contains('RecordingHandler'),
      'Handler name should be the class name, was: ' + name
    );
    Assert.isFalse(
      name.contains(':'),
      'Handler name must not contain object state, was: ' + name
    );
  }

  @IsTest
  static void runOutsideATriggerDoesNothing() {
    RecordingHandler handler = new RecordingHandler();
    handler.run();
    Assert.isTrue(
      handler.calls.isEmpty(),
      'run() must do nothing outside trigger context'
    );
  }

  @IsTest
  static void defaultEventMethodsDoNothing() {
    EmptyHandler handler = new EmptyHandler();
    for (System.TriggerOperation operation : System.TriggerOperation.values()) {
      handler.dispatch(operation);
    }
    Assert.isNotNull(handler, 'Default event methods must not throw');
  }
}
