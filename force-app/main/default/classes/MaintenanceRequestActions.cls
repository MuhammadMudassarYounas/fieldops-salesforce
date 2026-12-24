/**
 * The status actions on the maintenance request page (FR-REQ-006.1, FR-REQ-007.1), used by the
 * requestActions Lightning component.
 *
 * Status is read-only for every user, so it changes only here. Each action is offered only when the
 * status model allows it, the user can edit the request, and, for Approve, Reject and Cancel, the
 * user has FO360_Approve_Request. The same checks run again when the action is performed, and the
 * trigger and validation rules check the saved result.
 */
public with sharing class MaintenanceRequestActions {
  private static final List<ActionDefinition> DEFINITIONS = new List<ActionDefinition>{
    new ActionDefinition(
      'start_review',
      'Start Review',
      MaintenanceRequestService.STATUS_UNDER_REVIEW,
      new Set<String>{ MaintenanceRequestService.STATUS_NEW }
    ),
    new ActionDefinition(
      'request_information',
      'Request Information',
      MaintenanceRequestService.STATUS_PENDING_INFORMATION,
      new Set<String>{
        MaintenanceRequestService.STATUS_NEW,
        MaintenanceRequestService.STATUS_UNDER_REVIEW
      }
    ),
    new ActionDefinition(
      'resume_review',
      'Resume Review',
      MaintenanceRequestService.STATUS_UNDER_REVIEW,
      new Set<String>{ MaintenanceRequestService.STATUS_PENDING_INFORMATION }
    ),
    new ActionDefinition(
      'approve',
      'Approve',
      MaintenanceRequestService.STATUS_APPROVED,
      new Set<String>{ MaintenanceRequestService.STATUS_UNDER_REVIEW }
    ),
    new ActionDefinition(
      'reject',
      'Reject',
      MaintenanceRequestService.STATUS_REJECTED,
      new Set<String>{
        MaintenanceRequestService.STATUS_NEW,
        MaintenanceRequestService.STATUS_UNDER_REVIEW
      }
    ),
    new ActionDefinition(
      'cancel',
      'Cancel Request',
      MaintenanceRequestService.STATUS_CANCELLED,
      new Set<String>{
        MaintenanceRequestService.STATUS_NEW,
        MaintenanceRequestService.STATUS_UNDER_REVIEW,
        MaintenanceRequestService.STATUS_PENDING_INFORMATION,
        MaintenanceRequestService.STATUS_APPROVED
      }
    )
  };

  /** What the request page shows: the allowed actions and the reason values for Reject and Cancel. */
  @AuraEnabled
  public static Available getActions(Id requestId) {
    Available result = new Available();
    Maintenance_Request__c request = load(requestId);
    if (request == null || !canEdit(requestId)) {
      return result;
    }
    Boolean canApprove = FeatureManagement.checkPermission(
      MaintenanceRequestService.APPROVE_PERMISSION
    );
    for (ActionDefinition definition : DEFINITIONS) {
      if (definition.isAvailable(request.Status__c, canApprove)) {
        result.actions.add(new Action(definition));
      }
    }
    for (
      Schema.PicklistEntry entry : Maintenance_Request__c.Reason__c.getDescribe()
        .getPicklistValues()
    ) {
      if (entry.isActive()) {
        result.reasons.add(new Option(entry.getValue(), entry.getLabel()));
      }
    }
    return result;
  }

  /** Performs one action. Reason and comment are used by Reject and Cancel only. */
  @AuraEnabled
  public static void run(
    Id requestId,
    String actionName,
    String reason,
    String comment
  ) {
    Maintenance_Request__c request = load(requestId);
    ActionDefinition definition = find(actionName);
    Boolean canApprove = FeatureManagement.checkPermission(
      MaintenanceRequestService.APPROVE_PERMISSION
    );
    if (
      request == null ||
      definition == null ||
      !canEdit(requestId) ||
      !definition.isAvailable(request.Status__c, canApprove)
    ) {
      throw failure(System.Label.FO360_Error_Request_Action_Not_Allowed);
    }
    Maintenance_Request__c change = new Maintenance_Request__c(
      Id = requestId,
      Status__c = definition.targetStatus
    );
    if (definition.needsReason) {
      change.Reason__c = String.isBlank(reason) ? null : reason;
      change.Reason_Comment__c = String.isBlank(comment) ? null : comment;
    }
    try {
      // System mode: Status is read-only for users. Access was checked above, and the trigger and
      // validation rules still check the transition, the permission and the reason.
      Database.update(change, AccessLevel.SYSTEM_MODE);
    } catch (DmlException e) {
      throw failure(e.getDmlMessage(0));
    }
  }

  private static Maintenance_Request__c load(Id requestId) {
    List<Maintenance_Request__c> found = [
      SELECT Id, Status__c
      FROM Maintenance_Request__c
      WHERE Id = :requestId
      WITH USER_MODE
    ];
    return found.isEmpty() ? null : found[0];
  }

  private static Boolean canEdit(Id requestId) {
    List<UserRecordAccess> access = [
      SELECT RecordId, HasEditAccess
      FROM UserRecordAccess
      WHERE UserId = :UserInfo.getUserId() AND RecordId = :requestId
      WITH SYSTEM_MODE
    ];
    return !access.isEmpty() && access[0].HasEditAccess;
  }

  private static ActionDefinition find(String actionName) {
    for (ActionDefinition definition : DEFINITIONS) {
      if (definition.name == actionName) {
        return definition;
      }
    }
    return null;
  }

  private static AuraHandledException failure(String message) {
    AuraHandledException e = new AuraHandledException(message);
    e.setMessage(message);
    return e;
  }

  private class ActionDefinition {
    final String name;
    final String label;
    final String targetStatus;
    final Set<String> fromStatuses;
    final Boolean needsReason;
    final Boolean needsApprovePermission;

    ActionDefinition(
      String name,
      String label,
      String targetStatus,
      Set<String> fromStatuses
    ) {
      this.name = name;
      this.label = label;
      this.targetStatus = targetStatus;
      this.fromStatuses = fromStatuses;
      this.needsReason =
        targetStatus == MaintenanceRequestService.STATUS_REJECTED ||
        targetStatus == MaintenanceRequestService.STATUS_CANCELLED;
      this.needsApprovePermission = MaintenanceRequestService.NEEDS_APPROVE_PERMISSION.contains(
        targetStatus
      );
    }

    Boolean isAvailable(String status, Boolean canApprove) {
      return fromStatuses.contains(status) &&
        (!needsApprovePermission || canApprove);
    }
  }

  /** The actions and reason values for one request. */
  public class Available {
    @AuraEnabled
    public List<Action> actions = new List<Action>();
    @AuraEnabled
    public List<Option> reasons = new List<Option>();
  }

  /** One button on the request page. */
  public class Action {
    @AuraEnabled
    public String name;
    @AuraEnabled
    public String label;
    @AuraEnabled
    public Boolean needsReason;

    Action(ActionDefinition definition) {
      name = definition.name;
      label = definition.label;
      needsReason = definition.needsReason;
    }
  }

  /** One reason value. */
  public class Option {
    @AuraEnabled
    public String value;
    @AuraEnabled
    public String label;

    Option(String value, String label) {
      this.value = value;
      this.label = label;
    }
  }
}
