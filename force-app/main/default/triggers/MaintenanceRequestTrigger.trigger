/**
 * The only trigger on Maintenance_Request__c. Logic lives in MaintenanceRequestTriggerHandler.
 */
trigger MaintenanceRequestTrigger on Maintenance_Request__c(
  before insert,
  before update,
  before delete
) {
  new MaintenanceRequestTriggerHandler().run();
}
