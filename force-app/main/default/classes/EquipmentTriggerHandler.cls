/**
 * Equipment trigger handler. Keeps serial numbers unique per manufacturer (VR-AST-005).
 */
public inherited sharing class EquipmentTriggerHandler extends TriggerHandler {
  protected override void beforeInsert() {
    EquipmentService.setSerialKeys((List<Equipment__c>) Trigger.new);
  }

  protected override void beforeUpdate() {
    EquipmentService.setSerialKeys((List<Equipment__c>) Trigger.new);
  }
}
