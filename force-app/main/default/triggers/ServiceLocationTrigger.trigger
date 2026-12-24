/**
 * The only trigger on Service_Location__c. Logic lives in ServiceLocationTriggerHandler.
 */
trigger ServiceLocationTrigger on Service_Location__c(
  before update,
  before delete
) {
  new ServiceLocationTriggerHandler().run();
}
