import { createElement } from "lwc";
import { getRecord, notifyRecordUpdateAvailable } from "lightning/uiRecordApi";
import getActions from "@salesforce/apex/MaintenanceRequestActions.getActions";
import runAction from "@salesforce/apex/MaintenanceRequestActions.run";
import RequestActions from "c/requestActions";

jest.mock(
  "@salesforce/apex/MaintenanceRequestActions.getActions",
  () => ({ default: jest.fn() }),
  { virtual: true }
);
jest.mock(
  "@salesforce/apex/MaintenanceRequestActions.run",
  () => ({ default: jest.fn() }),
  { virtual: true }
);

const RECORD_ID = "a01000000000001AAA";
const REASONS = [
  { value: "Duplicate", label: "Duplicate" },
  { value: "Other", label: "Other" }
];
const NEW_REQUEST_ACTIONS = {
  actions: [
    { name: "start_review", label: "Start Review", needsReason: false },
    { name: "reject", label: "Reject", needsReason: true }
  ],
  reasons: REASONS
};

// Lets pending promises (the mocked Apex calls and the component's awaits) settle.
async function flush() {
  for (let i = 0; i < 5; i++) {
    // eslint-disable-next-line no-await-in-loop
    await Promise.resolve();
  }
}

async function render(available = NEW_REQUEST_ACTIONS) {
  getActions.mockResolvedValue(available);
  const element = createElement("c-request-actions", { is: RequestActions });
  element.recordId = RECORD_ID;
  document.body.appendChild(element);
  getRecord.emit({
    apiName: "Maintenance_Request__c",
    id: RECORD_ID,
    fields: { Status__c: { value: "New" } }
  });
  await flush();
  return element;
}

const find = (element, selector) => element.shadowRoot.querySelector(selector);

describe("c-request-actions", () => {
  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
  });

  it("shows the actions the server allows", async () => {
    const element = await render();

    const labels = [
      ...element.shadowRoot.querySelectorAll("lightning-button")
    ].map((button) => button.label);
    expect(getActions).toHaveBeenCalledWith({ requestId: RECORD_ID });
    expect(labels).toEqual(["Start Review", "Reject"]);
  });

  it("shows nothing when no action is allowed", async () => {
    const element = await render({ actions: [], reasons: [] });

    expect(find(element, "lightning-card")).toBeNull();
  });

  it("runs an action without a reason straight away", async () => {
    runAction.mockResolvedValue();
    const element = await render();

    find(element, 'lightning-button[data-name="start_review"]').click();
    await flush();

    expect(runAction).toHaveBeenCalledWith({
      requestId: RECORD_ID,
      actionName: "start_review",
      reason: null,
      comment: null
    });
    expect(notifyRecordUpdateAvailable).toHaveBeenCalledWith([
      { recordId: RECORD_ID }
    ]);
  });

  it("asks for a reason before rejecting", async () => {
    runAction.mockResolvedValue();
    const element = await render();

    find(element, 'lightning-button[data-name="reject"]').click();
    await flush();
    const reason = find(element, '[data-id="reason"]');
    expect(reason.options).toEqual(REASONS);
    expect(runAction).not.toHaveBeenCalled();

    reason.dispatchEvent(
      new CustomEvent("change", { detail: { value: "Other" } })
    );
    await flush();
    expect(find(element, '[data-id="comment"]').required).toBe(true);
    find(element, '[data-id="comment"]').dispatchEvent(
      new CustomEvent("change", { detail: { value: "Tenant moved out" } })
    );
    find(element, '[data-id="confirm"]').click();
    await flush();

    expect(runAction).toHaveBeenCalledWith({
      requestId: RECORD_ID,
      actionName: "reject",
      reason: "Other",
      comment: "Tenant moved out"
    });
  });

  it("goes back to the actions without rejecting", async () => {
    const element = await render();

    find(element, 'lightning-button[data-name="reject"]').click();
    await flush();
    find(element, '[data-id="back"]').click();
    await flush();

    expect(find(element, '[data-id="reason"]')).toBeNull();
    expect(runAction).not.toHaveBeenCalled();
  });

  it("shows the server's message when an action fails", async () => {
    runAction.mockRejectedValue({
      body: {
        message:
          "A reason is required. Choose why the request is being rejected or cancelled."
      }
    });
    const element = await render();

    find(element, 'lightning-button[data-name="reject"]').click();
    await flush();
    find(element, '[data-id="confirm"]').click();
    await flush();

    expect(find(element, '[data-id="error"]').textContent).toContain(
      "A reason is required."
    );
    expect(notifyRecordUpdateAvailable).not.toHaveBeenCalled();
  });
});
