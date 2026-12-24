/* eslint-disable @lwc/lwc/no-unexpected-wire-adapter-usages -- tests drive the wire adapter with emit() and error(), as documented for sfdx-lwc-jest */
import { createElement } from "lwc";
import { getRecord } from "lightning/uiRecordApi";
import PropertyMap from "c/propertyMap";

function record(fields) {
  const wrapped = {};
  Object.entries(fields).forEach(([name, value]) => {
    wrapped[name] = { value };
  });
  return { apiName: "Property__c", id: "a00000000000001AAA", fields: wrapped };
}

async function render() {
  const element = createElement("c-property-map", { is: PropertyMap });
  element.recordId = "a00000000000001AAA";
  document.body.appendChild(element);
  return element;
}

const flush = () => Promise.resolve();

describe("c-property-map", () => {
  afterEach(() => {
    while (document.body.firstChild) {
      document.body.removeChild(document.body.firstChild);
    }
    jest.clearAllMocks();
  });

  it("uses the coordinates when they are filled in", async () => {
    const element = await render();
    getRecord.emit(
      record({
        Name: "Marina Heights Tower",
        Street__c: "Al Marsa Street",
        City__c: "Dubai",
        Coordinates__Latitude__s: 25.08,
        Coordinates__Longitude__s: 55.14
      })
    );
    await flush();

    const map = element.shadowRoot.querySelector("lightning-map");
    expect(map).not.toBeNull();
    expect(map.mapMarkers).toEqual([
      {
        location: { Latitude: 25.08, Longitude: 55.14 },
        title: "Marina Heights Tower",
        description: "Al Marsa Street, Dubai"
      }
    ]);
  });

  it("falls back to the address when there are no coordinates", async () => {
    const element = await render();
    getRecord.emit(
      record({
        Name: "Najd Clinic",
        Street__c: "King Fahd Road",
        City__c: "Riyadh",
        State_Province__c: null,
        Postal_Code__c: "12211",
        Country__c: "Saudi Arabia",
        Coordinates__Latitude__s: null,
        Coordinates__Longitude__s: null
      })
    );
    await flush();

    const map = element.shadowRoot.querySelector("lightning-map");
    expect(map.mapMarkers[0].location).toEqual({
      Street: "King Fahd Road",
      City: "Riyadh",
      State: null,
      PostalCode: "12211",
      Country: "Saudi Arabia"
    });
  });

  it("asks for an address when there is no location", async () => {
    const element = await render();
    getRecord.emit(record({ Name: "Empty Site" }));
    await flush();

    expect(element.shadowRoot.querySelector("lightning-map")).toBeNull();
    expect(element.shadowRoot.querySelector("p").textContent).toContain(
      "Add an address or coordinates"
    );
  });

  it("shows an error when the property cannot be loaded", async () => {
    const element = await render();
    getRecord.error();
    await flush();

    const message = element.shadowRoot.querySelector('p[role="alert"]');
    expect(message.textContent).toContain("could not be loaded");
    expect(element.shadowRoot.querySelector("lightning-map")).toBeNull();
  });
});
