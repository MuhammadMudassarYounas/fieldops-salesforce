/**
 * The only trigger on Equipment__c. Logic lives in EquipmentTriggerHandler.
 */
trigger EquipmentTrigger on Equipment__c(before insert, before update) {
  new EquipmentTriggerHandler().run();
}
