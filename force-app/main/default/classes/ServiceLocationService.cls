/**
 * Keeps the service location hierarchy valid (FR-PRO-004.1, VR-PRO-003, VR-PRO-005).
 *
 * The `Level__c` formula and its validation rule stop a single location going deeper than three
 * levels. This class covers what they cannot see:
 * - moving a location that has children, which would push its children below level 3;
 * - deleting a location that still has child locations, which would orphan them.
 */
public with sharing class ServiceLocationService {
  private static final Integer MAX_LEVELS = 3;

  /** Before update: blocks moves that would put any child location deeper than three levels. */
  public static void checkMovedBranches(
    List<Service_Location__c> locations,
    Map<Id, Service_Location__c> oldById
  ) {
    List<Service_Location__c> moved = new List<Service_Location__c>();
    Set<Id> newParentIds = new Set<Id>();
    for (Service_Location__c location : locations) {
      if (
        location.Parent_Location__c !=
        oldById.get(location.Id).Parent_Location__c
      ) {
        moved.add(location);
        newParentIds.add(location.Parent_Location__c);
      }
    }
    if (moved.isEmpty()) {
      return;
    }
    newParentIds.remove(null);
    Map<Id, Service_Location__c> parents = new Map<Id, Service_Location__c>(
      [
        SELECT Id, Level__c
        FROM Service_Location__c
        WHERE Id IN :newParentIds
        WITH SYSTEM_MODE
      ]
    );
    Map<Id, Integer> depthBelow = depthBelow(
      new Map<Id, Service_Location__c>(moved).keySet()
    );
    for (Service_Location__c location : moved) {
      Service_Location__c parent = parents.get(location.Parent_Location__c);
      Integer newLevel = parent == null ? 1 : parent.Level__c.intValue() + 1;
      if (newLevel + depthBelow.get(location.Id) > MAX_LEVELS) {
        location.Parent_Location__c.addError(
          System.Label.FO360_Error_Location_Too_Deep
        );
      }
    }
  }

  /** Before delete: blocks deleting locations that still have child locations. */
  public static void blockDeletingParents(List<Service_Location__c> deleted) {
    Set<Id> withChildren = new Set<Id>();
    for (Service_Location__c child : [
      SELECT Parent_Location__c
      FROM Service_Location__c
      WHERE Parent_Location__c IN :deleted
      WITH SYSTEM_MODE
    ]) {
      withChildren.add(child.Parent_Location__c);
    }
    for (Service_Location__c location : deleted) {
      if (withChildren.contains(location.Id)) {
        location.addError(System.Label.FO360_Error_Location_Has_Children);
      }
    }
  }

  /** 0 = no children, 1 = children, 2 = grandchildren, for each location. */
  @TestVisible
  private static Map<Id, Integer> depthBelow(Set<Id> locationIds) {
    Map<Id, Integer> depth = new Map<Id, Integer>();
    for (Id locationId : locationIds) {
      depth.put(locationId, 0);
    }
    for (Service_Location__c child : [
      SELECT Parent_Location__c, (SELECT Id FROM Child_Locations__r LIMIT 1)
      FROM Service_Location__c
      WHERE Parent_Location__c IN :locationIds
      WITH SYSTEM_MODE
    ]) {
      Integer childDepth = child.Child_Locations__r.isEmpty() ? 1 : 2;
      if (childDepth > depth.get(child.Parent_Location__c)) {
        depth.put(child.Parent_Location__c, childDepth);
      }
    }
    return depth;
  }
}
