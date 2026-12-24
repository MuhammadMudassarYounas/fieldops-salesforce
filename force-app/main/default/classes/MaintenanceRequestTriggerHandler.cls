/**
 * Maintenance request trigger handler (FR-REQ-001 to FR-REQ-004, REQ status model, SP-005).
 */
public inherited sharing class MaintenanceRequestTriggerHandler extends TriggerHandler {
  protected override void beforeInsert() {
    MaintenanceRequestService.prepareNew(
      (List<Maintenance_Request__c>) Trigger.new
    );
  }

  protected override void beforeUpdate() {
    MaintenanceRequestService.prepareChanged(
      (List<Maintenance_Request__c>) Trigger.new,
      (Map<Id, Maintenance_Request__c>) Trigger.oldMap
    );
  }

  protected override void beforeDelete() {
    MaintenanceRequestService.blockDelete(
      (List<Maintenance_Request__c>) Trigger.old
    );
  }
}
