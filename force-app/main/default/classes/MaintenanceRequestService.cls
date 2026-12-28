/**
 * Maintenance request rules that run on every save (FR-REQ-001 to FR-REQ-004, REQ status model).
 *
 * - New requests always start as New, and Received At defaults to now (FR-REQ-001.4).
 * - An asset fills in its property and service location when they are blank (FR-REQ-001.3).
 * - The customer is always the property's customer (FR-REQ-001.2).
 * - A new request without a priority takes the asset's criticality (FR-REQ-004.1).
 * - Status changes must follow the status model; approving, rejecting and cancelling need
 *   FO360_Approve_Request (FR-REQ-006, FR-REQ-007).
 *
 * - Requests are never deleted, not even by administrators (SP-005). Administrators hold Delete only
 *   because Salesforce requires it for Modify All.
 *
 * Validation rules VR-REQ-001 to VR-REQ-009 run after this and check the result.
 */
public with sharing class MaintenanceRequestService {
  public static final String STATUS_NEW = 'New';
  public static final String STATUS_UNDER_REVIEW = 'Under Review';
  public static final String STATUS_PENDING_INFORMATION = 'Pending Information';
  public static final String STATUS_APPROVED = 'Approved';
  public static final String STATUS_IN_PROGRESS = 'In Progress';
  public static final String STATUS_RESOLVED = 'Resolved';
  public static final String STATUS_CLOSED = 'Closed';
  public static final String STATUS_REJECTED = 'Rejected';
  public static final String STATUS_CANCELLED = 'Cancelled';

  public static final String APPROVE_PERMISSION = 'FO360_Approve_Request';

  /** The status model: where a request may go from each status. Terminal statuses have no entry. */
  public static final Map<String, Set<String>> ALLOWED_TRANSITIONS = new Map<String, Set<String>>{
    STATUS_NEW => new Set<String>{
      STATUS_UNDER_REVIEW,
      STATUS_PENDING_INFORMATION,
      STATUS_REJECTED,
      STATUS_CANCELLED
    },
    STATUS_UNDER_REVIEW => new Set<String>{
      STATUS_PENDING_INFORMATION,
      STATUS_APPROVED,
      STATUS_IN_PROGRESS,
      STATUS_REJECTED,
      STATUS_CANCELLED
    },
    STATUS_PENDING_INFORMATION => new Set<String>{
      STATUS_UNDER_REVIEW,
      STATUS_CANCELLED
    },
    STATUS_APPROVED => new Set<String>{ STATUS_IN_PROGRESS, STATUS_CANCELLED },
    STATUS_IN_PROGRESS => new Set<String>{ STATUS_RESOLVED },
    STATUS_RESOLVED => new Set<String>{ STATUS_CLOSED, STATUS_IN_PROGRESS }
  };

  /** Statuses that only users with FO360_Approve_Request can set. */
  public static final Set<String> NEEDS_APPROVE_PERMISSION = new Set<String>{
    STATUS_APPROVED,
    STATUS_REJECTED,
    STATUS_CANCELLED
  };

  /** Before insert. */
  public static void prepareNew(List<Maintenance_Request__c> requests) {
    for (Maintenance_Request__c request : requests) {
      request.Status__c = STATUS_NEW;
      if (request.Received_At__c == null) {
        request.Received_At__c = Datetime.now();
      }
    }
    Map<Id, Equipment__c> assets = assetsOf(requests);
    for (Maintenance_Request__c request : requests) {
      Equipment__c asset = assets.get(request.Equipment__c);
      fillFromAsset(request, asset);
      if (request.Priority__c == null && asset != null) {
        request.Priority__c = asset.Criticality__c;
      }
    }
    setCustomers(requests);
  }

  /** Before update. */
  public static void prepareChanged(
    List<Maintenance_Request__c> requests,
    Map<Id, Maintenance_Request__c> oldById
  ) {
    List<Maintenance_Request__c> moved = new List<Maintenance_Request__c>();
    for (Maintenance_Request__c request : requests) {
      Maintenance_Request__c old = oldById.get(request.Id);
      if (
        request.Property__c != old.Property__c ||
        request.Equipment__c != old.Equipment__c
      ) {
        moved.add(request);
      }
    }
    if (!moved.isEmpty()) {
      Map<Id, Equipment__c> assets = assetsOf(moved);
      for (Maintenance_Request__c request : moved) {
        fillFromAsset(request, assets.get(request.Equipment__c));
      }
      setCustomers(moved);
    }
    checkStatusChanges(requests, oldById);
  }

  /** Rejects status changes the status model does not allow, or that need a permission the user lacks. */
  @TestVisible
  private static void checkStatusChanges(
    List<Maintenance_Request__c> requests,
    Map<Id, Maintenance_Request__c> oldById
  ) {
    Boolean canApprove = FeatureManagement.checkPermission(APPROVE_PERMISSION);
    for (Maintenance_Request__c request : requests) {
      String before = oldById.get(request.Id).Status__c;
      String after = request.Status__c;
      if (before == after) {
        continue;
      }
      if (!isAllowed(before, after)) {
        request.Status__c.addError(
          String.format(
            System.Label.FO360_Error_Request_Transition,
            new List<Object>{ before, after }
          )
        );
      } else if (NEEDS_APPROVE_PERMISSION.contains(after) && !canApprove) {
        request.Status__c.addError(
          System.Label.FO360_Error_Request_Approve_Permission
        );
      }
    }
  }

  /** Before delete: SP-005. */
  public static void blockDelete(List<Maintenance_Request__c> requests) {
    for (Maintenance_Request__c request : requests) {
      request.addError(System.Label.FO360_Error_Request_No_Delete);
    }
  }

  public static Boolean isAllowed(String fromStatus, String toStatus) {
    Set<String> targets = ALLOWED_TRANSITIONS.get(fromStatus);
    return targets != null && targets.contains(toStatus);
  }

  private static void fillFromAsset(
    Maintenance_Request__c request,
    Equipment__c asset
  ) {
    if (asset == null) {
      return;
    }
    if (request.Property__c == null) {
      request.Property__c = asset.Property__c;
    }
    if (
      request.Service_Location__c == null &&
      request.Property__c == asset.Property__c
    ) {
      request.Service_Location__c = asset.Service_Location__c;
    }
  }

  /** The customer is always the property's customer, so the two can never disagree. */
  private static void setCustomers(List<Maintenance_Request__c> requests) {
    Set<Id> propertyIds = new Set<Id>();
    for (Maintenance_Request__c request : requests) {
      propertyIds.add(request.Property__c);
    }
    propertyIds.remove(null);
    // System mode: the customer must be set even if the user cannot see the property's account.
    Map<Id, Property__c> properties = new Map<Id, Property__c>(
      [
        SELECT Id, Customer__c
        FROM Property__c
        WHERE Id IN :propertyIds
        WITH SYSTEM_MODE
      ]
    );
    for (Maintenance_Request__c request : requests) {
      Property__c property = properties.get(request.Property__c);
      request.Customer__c = property == null ? null : property.Customer__c;
    }
  }

  private static Map<Id, Equipment__c> assetsOf(
    List<Maintenance_Request__c> requests
  ) {
    Set<Id> assetIds = new Set<Id>();
    for (Maintenance_Request__c request : requests) {
      assetIds.add(request.Equipment__c);
    }
    assetIds.remove(null);
    if (assetIds.isEmpty()) {
      return new Map<Id, Equipment__c>();
    }
    return new Map<Id, Equipment__c>(
      [
        SELECT Id, Property__c, Service_Location__c, Criticality__c
        FROM Equipment__c
        WHERE Id IN :assetIds
        WITH SYSTEM_MODE
      ]
    );
  }
}
