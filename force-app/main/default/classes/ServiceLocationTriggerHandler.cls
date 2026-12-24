/**
 * Service location trigger handler. Keeps the location hierarchy valid (VR-PRO-003).
 */
public inherited sharing class ServiceLocationTriggerHandler extends TriggerHandler {
  protected override void beforeUpdate() {
    ServiceLocationService.checkMovedBranches(
      (List<Service_Location__c>) Trigger.new,
      (Map<Id, Service_Location__c>) Trigger.oldMap
    );
  }

  protected override void beforeDelete() {
    ServiceLocationService.blockDeletingParents(
      (List<Service_Location__c>) Trigger.old
    );
  }
}
