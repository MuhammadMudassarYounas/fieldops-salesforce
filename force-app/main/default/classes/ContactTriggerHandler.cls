/**
 * Contact trigger handler. Enforces the primary contact rule on customer contacts (VR-CUS-001).
 */
public inherited sharing class ContactTriggerHandler extends TriggerHandler {
  protected override void afterInsert() {
    CustomerContactService.afterSave((List<Contact>) Trigger.new, null);
  }

  protected override void afterUpdate() {
    CustomerContactService.afterSave(
      (List<Contact>) Trigger.new,
      (Map<Id, Contact>) Trigger.oldMap
    );
  }

  protected override void afterDelete() {
    CustomerContactService.afterDelete((List<Contact>) Trigger.old);
  }

  protected override void afterUndelete() {
    CustomerContactService.afterSave((List<Contact>) Trigger.new, null);
  }
}
