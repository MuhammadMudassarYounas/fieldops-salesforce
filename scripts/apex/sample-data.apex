// FieldOps 360 — sample customers, contacts, properties, locations, equipment and requests for demos and UAT in a
// development org. Run with:  sf apex run --file scripts/apex/sample-data.apex --target-org fieldops
// All companies and people are fictional; emails use example.com. Safe to run again: customers
// that already exist (by name) are skipped.

Id customerType = Schema.SObjectType.Account.getRecordTypeInfosByDeveloperName()
  .get('Customer')
  .getRecordTypeId();
String domain = 'fo360.' + UserInfo.getOrganizationId().toLowerCase() + '.demo';
List<User> managers = [
  SELECT Id
  FROM User
  WHERE Username = :('omar.haddad@' + domain)
  LIMIT 1
];
Id accountManagerId = managers.isEmpty()
  ? UserInfo.getUserId()
  : managers[0].Id;

// name, type, status, industry, country, SLA tier, phone, website
List<List<String>> customers = new List<List<String>>{
  new List<String>{
    'Al Noor Towers LLC',
    'Commercial',
    'Active',
    'Other',
    'United Arab Emirates',
    'Premium',
    '+971 4 000 1001',
    'https://alnoortowers.example.com'
  },
  new List<String>{
    'Gulf Horizon Hotels',
    'Commercial',
    'Active',
    'Hospitality',
    'United Arab Emirates',
    'Premium',
    '+971 2 000 1002',
    'https://gulfhorizon.example.com'
  },
  new List<String>{
    'Crescent Bay Residences',
    'Residential',
    'Active',
    'Other',
    'United Arab Emirates',
    'Standard',
    '+971 4 000 1003',
    'https://crescentbay.example.com'
  },
  new List<String>{
    'Najd Medical Centre',
    'Commercial',
    'Active',
    'Healthcare',
    'Saudi Arabia',
    'Premium',
    '+966 11 000 1004',
    'https://najdmedical.example.com'
  },
  new List<String>{
    'Pearl Coast Schools',
    'Commercial',
    'On Hold',
    'Education',
    'Qatar',
    'Standard',
    '+974 4000 1005',
    'https://pearlcoast.example.com'
  },
  new List<String>{
    'Ministry Facilities Office (Demo)',
    'Government',
    'Active',
    'Other',
    'Saudi Arabia',
    'Standard',
    '+966 11 000 1006',
    null
  },
  new List<String>{
    'Oasis Retail Mall',
    'Commercial',
    'Inactive',
    'Retail',
    'Oman',
    'Standard',
    '+968 2400 1007',
    'https://oasismall.example.com'
  }
};

// customer name => contacts: first name, last name, title, roles, preferred channel
Map<String, List<List<String>>> contactsByCustomer = new Map<String, List<List<String>>>{
  'Al Noor Towers LLC' => new List<List<String>>{
    new List<String>{
      'Ahmed',
      'Khan',
      'Facilities Manager',
      'Primary;Authorised Requester',
      'Email'
    },
    new List<String>{
      'Sara',
      'Ali',
      'Building Supervisor',
      'Site Contact;Authorised Requester',
      'Phone'
    },
    new List<String>{ 'Karim', 'Saleh', 'Finance Officer', 'Billing', 'Email' }
  },
  'Gulf Horizon Hotels' => new List<List<String>>{
    new List<String>{
      'Mariam',
      'Al Suwaidi',
      'Director of Engineering',
      'Primary;Authorised Requester',
      'Email'
    },
    new List<String>{
      'Joseph',
      'Mathew',
      'Chief Engineer',
      'Site Contact;Authorised Requester',
      'Phone'
    }
  },
  'Crescent Bay Residences' => new List<List<String>>{
    new List<String>{
      'Hassan',
      'Rahman',
      'Community Manager',
      'Primary;Authorised Requester;Billing',
      'Email'
    },
    new List<String>{
      'Anita',
      'Fernandes',
      'Concierge Lead',
      'Site Contact',
      'Phone'
    }
  },
  'Najd Medical Centre' => new List<List<String>>{
    new List<String>{
      'Faisal',
      'Al Otaibi',
      'Operations Director',
      'Primary;Authorised Requester',
      'Email'
    },
    new List<String>{
      'Noura',
      'Al Qahtani',
      'Biomedical Engineer',
      'Site Contact;Authorised Requester',
      'Email'
    },
    new List<String>{
      'Imran',
      'Siddiqui',
      'Accounts Payable',
      'Billing',
      'Email'
    }
  },
  'Pearl Coast Schools' => new List<List<String>>{
    new List<String>{
      'Aisha',
      'Al Kuwari',
      'Estates Manager',
      'Primary;Authorised Requester',
      'Email'
    }
  },
  'Ministry Facilities Office (Demo)' => new List<List<String>>{
    new List<String>{
      'Turki',
      'Al Harbi',
      'Maintenance Coordinator',
      'Primary;Authorised Requester',
      'Email'
    }
  },
  'Oasis Retail Mall' => new List<List<String>>{
    new List<String>{
      'Salim',
      'Al Balushi',
      'Mall Manager',
      'Primary',
      'Email'
    }
  }
};

Set<String> names = new Set<String>();
for (List<String> c : customers) {
  names.add(c[0]);
}
Set<String> existing = new Set<String>();
for (Account a : [SELECT Name FROM Account WHERE Name IN :names]) {
  existing.add(a.Name);
}

// Demo data is loaded on purpose, so duplicate alerts must not stop it.
Database.DMLOptions allowDuplicates = new Database.DMLOptions();
allowDuplicates.DuplicateRuleHeader.allowSave = true;

List<Account> newCustomers = new List<Account>();
for (List<String> c : customers) {
  if (existing.contains(c[0])) {
    continue;
  }
  Account a = new Account(
    RecordTypeId = customerType,
    Name = c[0],
    Customer_Type__c = c[1],
    Customer_Status__c = c[2] == 'Inactive' ? 'Active' : c[2], // set Inactive after contacts exist
    Industry = c[3],
    Country__c = c[4],
    SLA_Tier__c = c[5],
    Phone = c[6],
    Website = c[7],
    Account_Manager__c = accountManagerId
  );
  a.setOptions(allowDuplicates);
  newCustomers.add(a);
}
insert newCustomers;

List<Contact> contacts = new List<Contact>();
for (Account a : newCustomers) {
  Integer n = 0;
  for (List<String> p : contactsByCustomer.get(a.Name)) {
    n++;
    Contact ct = new Contact(
      AccountId = a.Id,
      FirstName = p[0],
      LastName = p[1],
      Title = p[2],
      Contact_Roles__c = p[3],
      Preferred_Channel__c = p[4],
      Email = (p[0] + '.' + p[1]).replace(' ', '').toLowerCase() +
        '@example.com',
      MobilePhone = '+971 50 000 ' + String.valueOf(contacts.size() + 2000),
      Active__c = true
    );
    ct.setOptions(allowDuplicates);
    contacts.add(ct);
  }
}
insert contacts;

// Customers that should end Inactive (status changes are tracked in history).
List<Account> toDeactivate = new List<Account>();
for (List<String> c : customers) {
  if (c[2] == 'Inactive' && !existing.contains(c[0])) {
    for (Account a : newCustomers) {
      if (a.Name == c[0]) {
        toDeactivate.add(
          new Account(Id = a.Id, Customer_Status__c = 'Inactive')
        );
      }
    }
  }
}
update toDeactivate;

System.debug(
  'Created ' +
    newCustomers.size() +
    ' customers and ' +
    contacts.size() +
    ' contacts; skipped ' +
    existing.size() +
    ' that already existed.'
);

// ---------------------------------------------------------------- Properties and service locations
// Only active customers get properties (VR-PRO-001): Pearl Coast Schools (On Hold) and
// Oasis Retail Mall (Inactive) have none on purpose.
// customer, property name, type, street, city, emirate/state, country, region, latitude, longitude, access instructions
List<List<String>> properties = new List<List<String>>{
  new List<String>{
    'Al Noor Towers LLC',
    'Al Noor Tower A',
    'Office',
    'Sheikh Zayed Road, Plot 12',
    'Dubai',
    'Dubai',
    'United Arab Emirates',
    'Dubai North',
    '25.2048',
    '55.2708',
    'Security desk at the main lobby. Contractor parking on level B1.'
  },
  new List<String>{
    'Al Noor Towers LLC',
    'Al Noor Residences',
    'Residential building',
    'Al Barsha 1, Street 21',
    'Dubai',
    'Dubai',
    'United Arab Emirates',
    'Dubai South',
    '25.1100',
    '55.2000',
    'Gate code from the site contact. Lift 3 is the service lift.'
  },
  new List<String>{
    'Gulf Horizon Hotels',
    'Gulf Horizon Corniche Hotel',
    'Hotel',
    'Corniche Road West',
    'Abu Dhabi',
    'Abu Dhabi',
    'United Arab Emirates',
    'Abu Dhabi',
    '24.4539',
    '54.3773',
    'Use the staff entrance behind the hotel. Ask for the duty engineer.'
  },
  new List<String>{
    'Crescent Bay Residences',
    'Crescent Bay Building 3',
    'Residential building',
    'Dubai Marina, Crescent Walk',
    'Dubai',
    'Dubai',
    'United Arab Emirates',
    'Dubai South',
    '25.0800',
    '55.1400',
    'Concierge issues a visitor badge.'
  },
  new List<String>{
    'Najd Medical Centre',
    'Najd Medical Centre Main Campus',
    'Hospital',
    'King Fahd Road',
    'Riyadh',
    'Riyadh Province',
    'Saudi Arabia',
    'Riyadh',
    '24.7136',
    '46.6753',
    'Report to facilities office, ground floor, before entering clinical areas.'
  },
  new List<String>{
    'Ministry Facilities Office (Demo)',
    'Ministry Annex (Demo)',
    'Office',
    'Olaya Street',
    'Riyadh',
    'Riyadh Province',
    'Saudi Arabia',
    'Riyadh',
    null,
    null,
    'Visitor pass required 24 hours in advance.'
  }
};
// property name => locations: name, type, parent name (null = top level)
Map<String, List<List<String>>> locationsByProperty = new Map<String, List<List<String>>>{
  'Al Noor Tower A' => new List<List<String>>{
    new List<String>{ 'Tower A', 'Building', null },
    new List<String>{ 'Floor 12', 'Floor', 'Tower A' },
    new List<String>{ 'Unit 1204', 'Unit', 'Floor 12' },
    new List<String>{ 'Basement B1', 'Floor', 'Tower A' },
    new List<String>{ 'Chiller Plant Room', 'Plant room', 'Basement B1' },
    new List<String>{ 'Roof', 'Roof', null }
  },
  'Gulf Horizon Corniche Hotel' => new List<List<String>>{
    new List<String>{ 'Main Building', 'Building', null },
    new List<String>{ 'Floor 5', 'Floor', 'Main Building' },
    new List<String>{ 'Room 512', 'Room', 'Floor 5' },
    new List<String>{ 'Kitchen', 'Room', 'Main Building' },
    new List<String>{ 'Pool Deck', 'Outdoor area', null }
  },
  'Crescent Bay Building 3' => new List<List<String>>{
    new List<String>{ 'Floor 7', 'Floor', null },
    new List<String>{ 'Apartment 703', 'Unit', 'Floor 7' }
  },
  'Najd Medical Centre Main Campus' => new List<List<String>>{
    new List<String>{ 'Clinic Block', 'Building', null },
    new List<String>{ 'Ground Floor', 'Floor', 'Clinic Block' },
    new List<String>{ 'Radiology', 'Room', 'Ground Floor' }
  }
};

Map<String, Account> customersByName = new Map<String, Account>();
for (Account a : [
  SELECT
    Id,
    Name,
    (SELECT Id, Contact_Roles__c FROM Contacts WHERE Active__c = TRUE)
  FROM Account
  WHERE RecordType.DeveloperName = 'Customer'
]) {
  customersByName.put(a.Name, a);
}
Set<String> existingProperties = new Set<String>();
for (Property__c p : [SELECT Name FROM Property__c]) {
  existingProperties.add(p.Name);
}

List<Property__c> newProperties = new List<Property__c>();
for (List<String> p : properties) {
  Account owner = customersByName.get(p[0]);
  if (owner == null || existingProperties.contains(p[1])) {
    continue;
  }
  Id siteContactId;
  for (Contact ct : owner.Contacts) {
    if (
      ct.Contact_Roles__c != null &&
      ct.Contact_Roles__c.contains('Site Contact')
    ) {
      siteContactId = ct.Id;
    }
  }
  newProperties.add(
    new Property__c(
      Customer__c = owner.Id,
      Name = p[1],
      Property_Type__c = p[2],
      Street__c = p[3],
      City__c = p[4],
      State_Province__c = p[5],
      Country__c = p[6],
      Service_Region__c = p[7],
      Coordinates__Latitude__s = p[8] == null ? null : Decimal.valueOf(p[8]),
      Coordinates__Longitude__s = p[9] == null ? null : Decimal.valueOf(p[9]),
      Access_Instructions__c = p[10],
      Site_Contact__c = siteContactId,
      Status__c = 'Active'
    )
  );
}
insert newProperties;

// Locations are inserted level by level, so each parent exists before its children.
Integer locationCount = 0;
for (Property__c prop : newProperties) {
  List<List<String>> wanted = locationsByProperty.get(prop.Name);
  if (wanted == null) {
    continue;
  }
  Map<String, Id> idByName = new Map<String, Id>();
  for (Integer level = 1; level <= 3; level++) {
    List<Service_Location__c> batch = new List<Service_Location__c>();
    for (List<String> l : wanted) {
      Boolean ready =
        idByName.containsKey(l[0]) == false &&
        (l[2] == null ? level == 1 : idByName.containsKey(l[2]));
      if (ready) {
        batch.add(
          new Service_Location__c(
            Property__c = prop.Id,
            Name = l[0],
            Location_Type__c = l[1],
            Parent_Location__c = l[2] == null ? null : idByName.get(l[2]),
            Active__c = true
          )
        );
      }
    }
    insert batch;
    for (Service_Location__c sl : batch) {
      idByName.put(sl.Name, sl.Id);
    }
    locationCount += batch.size();
  }
}
System.debug(
  'Created ' +
    newProperties.size() +
    ' properties and ' +
    locationCount +
    ' service locations.'
);

// ---------------------------------------------------------------- Equipment (assets)
// Fictional serial numbers. Assets that already exist on a property (by name) are skipped.
// property, asset name, category, location (null = whole property), status, criticality,
// manufacturer, model, serial, years since install, warranty days left (null = no warranty)
List<List<Object>> assetRows = new List<List<Object>>{
  new List<Object>{
    'Al Noor Tower A',
    'Chiller 1',
    'HVAC',
    'Chiller Plant Room',
    'Operational',
    'High',
    'Carrier',
    '30XA-500',
    'CXA-0001',
    4,
    400
  },
  new List<Object>{
    'Al Noor Tower A',
    'Chiller 2',
    'HVAC',
    'Chiller Plant Room',
    'Needs attention',
    'High',
    'Carrier',
    '30XA-500',
    'CXA-0002',
    4,
    30
  },
  new List<Object>{
    'Al Noor Tower A',
    'Passenger Lift 1',
    'Lift & escalator',
    'Tower A',
    'Operational',
    'Critical',
    'Otis',
    'Gen2',
    'OT-77120',
    6,
    -90
  },
  new List<Object>{
    'Al Noor Tower A',
    'Fire Pump',
    'Fire & safety',
    'Basement B1',
    'Operational',
    'Critical',
    'Grundfos',
    'NKF 80',
    'GF-55810',
    2,
    700
  },
  new List<Object>{
    'Al Noor Tower A',
    'Rooftop Exhaust Fan',
    'HVAC',
    'Roof',
    'Out of service',
    'Medium',
    'Daikin',
    'RXF-12',
    'DK-90311',
    8,
    null
  },
  new List<Object>{
    'Gulf Horizon Corniche Hotel',
    'Standby Generator',
    'Generator',
    'Main Building',
    'Operational',
    'Critical',
    'Cummins',
    'C1100D5',
    'CU-22014',
    3,
    45
  },
  new List<Object>{
    'Gulf Horizon Corniche Hotel',
    'Kitchen Extract Hood',
    'HVAC',
    'Kitchen',
    'Operational',
    'Medium',
    'Halton',
    'KVF',
    'HT-40021',
    5,
    -400
  },
  new List<Object>{
    'Gulf Horizon Corniche Hotel',
    'Pool Circulation Pump',
    'Pumps',
    'Pool Deck',
    'Needs attention',
    'Low',
    'Pentair',
    'WhisperFlo',
    'PT-11873',
    1,
    500
  }
};

Map<String, Property__c> propertyByName = new Map<String, Property__c>();
for (Property__c p : [
  SELECT
    Id,
    Name,
    (SELECT Name FROM Equipment__r),
    (SELECT Id, Name FROM Service_Locations__r)
  FROM Property__c
]) {
  propertyByName.put(p.Name, p);
}
List<Equipment__c> newAssets = new List<Equipment__c>();
for (List<Object> a : assetRows) {
  Property__c prop = propertyByName.get((String) a[0]);
  if (prop == null) {
    continue;
  }
  Boolean exists = false;
  for (Equipment__c e : prop.Equipment__r) {
    exists = exists || e.Name == (String) a[1];
  }
  if (exists) {
    continue;
  }
  Id locationId;
  for (Service_Location__c sl : prop.Service_Locations__r) {
    if (sl.Name == (String) a[3]) {
      locationId = sl.Id;
    }
  }
  Date installed = Date.today().addYears(-(Integer) a[9]);
  newAssets.add(
    new Equipment__c(
      Property__c = prop.Id,
      Name = (String) a[1],
      Category__c = (String) a[2],
      Service_Location__c = locationId,
      Status__c = (String) a[4],
      Criticality__c = (String) a[5],
      Manufacturer__c = (String) a[6],
      Model__c = (String) a[7],
      Serial_Number__c = (String) a[8],
      Install_Date__c = installed,
      Warranty_Start_Date__c = a[10] == null ? null : installed,
      Warranty_End_Date__c = a[10] == null
        ? null
        : Date.today().addDays((Integer) a[10])
    )
  );
}
insert newAssets;
System.debug('Created ' + newAssets.size() + ' equipment records.');

// ---------------------------------------------------------------- Maintenance requests
// Requests that already exist on a property (by subject) are skipped. Each request starts as New and
// is then moved through the status model as a coordinator would; the running administrator needs the
// FO360 System Administrator group (scripts/apex/post-deploy.apex) for Approve and Reject.
// property, subject, channel, category, sub-category, priority (null = from the asset), asset,
// path of status changes ('' = stays New), reason for Reject or Cancel
List<List<String>> requestRows = new List<List<String>>{
  new List<String>{
    'Al Noor Tower A',
    'No cooling on floor 12',
    'Phone',
    'HVAC',
    'No cooling',
    null,
    'Chiller 2',
    'Under Review',
    null
  },
  new List<String>{
    'Al Noor Tower A',
    'Passenger lift stuck at level 9',
    'WhatsApp',
    'Lift & escalator',
    'Lift stuck',
    'Critical',
    'Passenger Lift 1',
    'Under Review;Approved',
    null
  },
  new List<String>{
    'Al Noor Tower A',
    'Water dripping in unit 1204',
    'Email',
    'Plumbing',
    'Leak',
    'Medium',
    null,
    '',
    null
  },
  new List<String>{
    'Al Noor Tower A',
    'Fire alarm panel shows a fault',
    'Phone',
    'Fire & safety',
    'Alarm fault',
    'High',
    null,
    'Pending Information',
    null
  },
  new List<String>{
    'Gulf Horizon Corniche Hotel',
    'Kitchen extract hood noisy',
    'Email',
    'HVAC',
    'Noise',
    null,
    'Kitchen Extract Hood',
    '',
    null
  },
  new List<String>{
    'Gulf Horizon Corniche Hotel',
    'Pool pump leaking',
    'Phone',
    'Plumbing',
    'Leak',
    'Low',
    'Pool Circulation Pump',
    'Under Review;Approved',
    null
  },
  new List<String>{
    'Gulf Horizon Corniche Hotel',
    'Same leak reported again by night manager',
    'Phone',
    'Plumbing',
    'Leak',
    'Low',
    null,
    'Rejected',
    'Duplicate'
  }
};

Map<String, Property__c> requestProperties = new Map<String, Property__c>();
for (Property__c p : [
  SELECT
    Id,
    Name,
    Customer__c,
    (SELECT Subject__c FROM Maintenance_Requests__r),
    (SELECT Id, Name FROM Equipment__r)
  FROM Property__c
]) {
  requestProperties.put(p.Name, p);
}
Map<Id, Id> requesterByCustomer = new Map<Id, Id>();
for (Contact c : [
  SELECT Id, AccountId
  FROM Contact
  WHERE Is_Authorised_Requester__c = TRUE
  ORDER BY CreatedDate
]) {
  if (!requesterByCustomer.containsKey(c.AccountId)) {
    requesterByCustomer.put(c.AccountId, c.Id);
  }
}

List<Maintenance_Request__c> newRequests = new List<Maintenance_Request__c>();
List<List<String>> newRequestRows = new List<List<String>>();
for (List<String> r : requestRows) {
  Property__c prop = requestProperties.get(r[0]);
  if (prop == null || !requesterByCustomer.containsKey(prop.Customer__c)) {
    continue;
  }
  Boolean exists = false;
  for (Maintenance_Request__c existing : prop.Maintenance_Requests__r) {
    exists = exists || existing.Subject__c == r[1];
  }
  if (exists) {
    continue;
  }
  Id assetId;
  for (Equipment__c asset : prop.Equipment__r) {
    if (asset.Name == r[6]) {
      assetId = asset.Id;
    }
  }
  newRequests.add(
    new Maintenance_Request__c(
      Property__c = prop.Id,
      Equipment__c = assetId,
      Requester__c = requesterByCustomer.get(prop.Customer__c),
      Subject__c = r[1],
      Description__c = r[1] + '. Reported by the customer.',
      Channel__c = r[2],
      Category__c = r[3],
      Sub_Category__c = r[4],
      Priority__c = r[5],
      Received_At__c = Datetime.now().addHours(-newRequests.size() - 1)
    )
  );
  newRequestRows.add(r);
}
insert newRequests;

// Status is read-only for users, so the status changes are saved in system mode. The trigger and the
// validation rules still check the status model, the permission and the reason.
for (Integer i = 0; i < newRequests.size(); i++) {
  List<String> r = newRequestRows[i];
  if (String.isBlank(r[7])) {
    continue;
  }
  for (String status : r[7].split(';')) {
    Maintenance_Request__c change = new Maintenance_Request__c(
      Id = newRequests[i].Id,
      Status__c = status
    );
    if (status == 'Rejected' || status == 'Cancelled') {
      change.Reason__c = r[8];
    }
    Database.update(change, AccessLevel.SYSTEM_MODE);
  }
}
System.debug('Created ' + newRequests.size() + ' maintenance requests.');
