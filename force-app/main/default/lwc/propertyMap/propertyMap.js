/**
 * Shows a property on a map (FR-PRO-003.2). Uses the coordinates when they are filled in,
 * otherwise the street address. Fields are optional, so users without access to a field
 * still see the map.
 */
import { LightningElement, api, wire } from "lwc";
import { getRecord } from "lightning/uiRecordApi";

const FIELDS = {
  name: "Property__c.Name",
  street: "Property__c.Street__c",
  city: "Property__c.City__c",
  state: "Property__c.State_Province__c",
  postalCode: "Property__c.Postal_Code__c",
  country: "Property__c.Country__c",
  latitude: "Property__c.Coordinates__Latitude__s",
  longitude: "Property__c.Coordinates__Longitude__s"
};

export default class PropertyMap extends LightningElement {
  @api recordId;

  property;
  errorMessage;

  @wire(getRecord, {
    recordId: "$recordId",
    optionalFields: Object.values(FIELDS)
  })
  wiredProperty({ data, error }) {
    if (data) {
      this.property = data;
      this.errorMessage = undefined;
    } else if (error) {
      this.property = undefined;
      this.errorMessage = "The map could not be loaded.";
    }
  }

  value(key) {
    const fieldName = FIELDS[key].split(".")[1];
    const field = this.property?.fields?.[fieldName];
    return field ? field.value : null;
  }

  get hasCoordinates() {
    return this.value("latitude") != null && this.value("longitude") != null;
  }

  get hasAddress() {
    return Boolean(this.value("street") || this.value("city"));
  }

  get mapMarkers() {
    if (!this.property || (!this.hasCoordinates && !this.hasAddress)) {
      return [];
    }
    const location = this.hasCoordinates
      ? {
          Latitude: this.value("latitude"),
          Longitude: this.value("longitude")
        }
      : {
          Street: this.value("street"),
          City: this.value("city"),
          State: this.value("state"),
          PostalCode: this.value("postalCode"),
          Country: this.value("country")
        };
    return [
      {
        location,
        title: this.value("name"),
        description: [this.value("street"), this.value("city")]
          .filter(Boolean)
          .join(", ")
      }
    ];
  }

  get hasMarkers() {
    return this.mapMarkers.length > 0;
  }

  get showEmptyMessage() {
    return Boolean(this.property) && !this.hasMarkers;
  }
}
