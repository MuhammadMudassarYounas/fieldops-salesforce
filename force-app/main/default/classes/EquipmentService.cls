/**
 * Equipment (asset) rules that validation rules cannot express (FR-AST-002.2, VR-AST-005).
 *
 * A serial number must be unique for the same manufacturer. The service keeps a normalised
 * `Serial_Key__c` ("MANUFACTURER:SERIAL", trimmed and upper case). The field's unique index is the
 * final guard; this class turns a clash into a clear message on the Serial Number field, including
 * clashes between records in the same save.
 */
public with sharing class EquipmentService {
  /** Before insert and before update: sets the serial key and rejects duplicate serials. */
  public static void setSerialKeys(List<Equipment__c> assets) {
    Map<String, Equipment__c> firstByKey = new Map<String, Equipment__c>();
    for (Equipment__c asset : assets) {
      asset.Serial_Key__c = serialKey(
        asset.Manufacturer__c,
        asset.Serial_Number__c
      );
      if (asset.Serial_Key__c == null) {
        continue;
      }
      if (firstByKey.containsKey(asset.Serial_Key__c)) {
        asset.Serial_Number__c.addError(
          System.Label.FO360_Error_Duplicate_Serial
        );
      } else {
        firstByKey.put(asset.Serial_Key__c, asset);
      }
    }
    if (firstByKey.isEmpty()) {
      return;
    }
    // System mode: the check must see every asset, whatever the user can read.
    for (Equipment__c existing : [
      SELECT Id, Serial_Key__c
      FROM Equipment__c
      WHERE Serial_Key__c IN :firstByKey.keySet()
      WITH SYSTEM_MODE
    ]) {
      Equipment__c incoming = firstByKey.get(
        existing.Serial_Key__c.toUpperCase()
      );
      if (incoming != null && incoming.Id != existing.Id) {
        incoming.Serial_Number__c.addError(
          System.Label.FO360_Error_Duplicate_Serial
        );
      }
    }
  }

  /** "MANUFACTURER:SERIAL" in upper case, or null when there is no serial number. */
  @TestVisible
  private static String serialKey(String manufacturer, String serialNumber) {
    if (String.isBlank(serialNumber)) {
      return null;
    }
    String maker = manufacturer == null
      ? ''
      : manufacturer.trim().toUpperCase();
    return maker + ':' + serialNumber.trim().toUpperCase();
  }
}
