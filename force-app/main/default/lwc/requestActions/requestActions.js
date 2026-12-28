import { LightningElement, api, wire } from "lwc";
import { getRecord, notifyRecordUpdateAvailable } from "lightning/uiRecordApi";
import { ShowToastEvent } from "lightning/platformShowToastEvent";
import getActions from "@salesforce/apex/MaintenanceRequestActions.getActions";
import runAction from "@salesforce/apex/MaintenanceRequestActions.run";
import STATUS_FIELD from "@salesforce/schema/Maintenance_Request__c.Status__c";

/**
 * FR-REQ-006.1 Shows the status actions the server allows for this request and this user.
 * Reject and Cancel ask for a reason first (FR-REQ-007.1). The server checks everything again.
 */
export default class RequestActions extends LightningElement {
  @api recordId;

  actions = [];
  reasons = [];
  pendingAction;
  reason;
  comment;
  errorMessage;
  isWorking = false;

  // Reloads the actions whenever the status changes, including after an action here.
  @wire(getRecord, { recordId: "$recordId", fields: [STATUS_FIELD] })
  wiredStatus({ data }) {
    if (data) {
      this.loadActions();
    }
  }

  get hasActions() {
    return this.actions.length > 0 || Boolean(this.errorMessage);
  }

  get commentRequired() {
    return this.reason === "Other";
  }

  async loadActions() {
    try {
      const result = await getActions({ requestId: this.recordId });
      this.actions = result.actions || [];
      this.reasons = result.reasons || [];
    } catch (error) {
      this.actions = [];
      this.errorMessage = messageOf(error);
    }
  }

  handleAction(event) {
    const action = this.actions.find(
      (candidate) => candidate.name === event.target.dataset.name
    );
    this.errorMessage = undefined;
    if (action.needsReason) {
      this.pendingAction = action;
      this.reason = undefined;
      this.comment = undefined;
      return;
    }
    this.perform(action);
  }

  handleReasonChange(event) {
    this.reason = event.detail.value;
  }

  handleCommentChange(event) {
    this.comment = event.detail.value;
  }

  handleBack() {
    this.pendingAction = undefined;
    this.errorMessage = undefined;
  }

  handleConfirm() {
    this.perform(this.pendingAction);
  }

  async perform(action) {
    this.isWorking = true;
    this.errorMessage = undefined;
    try {
      await runAction({
        requestId: this.recordId,
        actionName: action.name,
        reason: this.reason || null,
        comment: this.comment || null
      });
      this.pendingAction = undefined;
      this.dispatchEvent(
        new ShowToastEvent({
          title: `${action.label}: done`,
          variant: "success"
        })
      );
      await notifyRecordUpdateAvailable([{ recordId: this.recordId }]);
    } catch (error) {
      this.errorMessage = messageOf(error);
    } finally {
      this.isWorking = false;
    }
  }
}

function messageOf(error) {
  return (error && error.body && error.body.message) || "Something went wrong.";
}
