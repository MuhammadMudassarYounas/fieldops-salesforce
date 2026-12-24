# FieldOps 360 — Salesforce application

FieldOps 360 is a Salesforce field service and facility maintenance management platform: customers, properties, assets, maintenance requests, work orders, technicians, preventive maintenance, SLAs, vendors and expenses.

The business and technical documentation lives in a separate repository: [fieldops-documentation](https://github.com/MuhammadMudassarYounas/fieldops-documentation). Every component here traces to a requirement ID there (for example `FR-REQ-002`).

## Project rule

No feature is coded until its business requirement, user permissions, data model and acceptance criteria are documented.

## Structure

| Path                                         | Contents                                                                    |
| -------------------------------------------- | --------------------------------------------------------------------------- |
| `force-app/main/default/applications`        | The FieldOps 360 Lightning app                                              |
| `force-app/main/default/objects`             | Custom objects, fields, custom metadata types and platform events           |
| `force-app/main/default/globalValueSets`     | Shared picklist values (priorities, categories, skills, regions, countries) |
| `force-app/main/default/customMetadata`      | Configuration records (`FieldOps_Setting.Default`, service regions)         |
| `force-app/main/default/classes`             | Apex classes and their tests                                                |
| `force-app/main/default/triggers`            | One trigger per object; each only calls its handler                         |
| `force-app/main/default/permissionsets`      | Capability permission sets (`FO360_*`)                                      |
| `force-app/main/default/permissionsetgroups` | One permission set group per persona                                        |
| `scripts/apex/post-deploy.apex`              | One-time setup after deploying to an org                                    |

## Foundation components

| Component                                                | Purpose                                                          | Requirement      |
| -------------------------------------------------------- | ---------------------------------------------------------------- | ---------------- |
| `TriggerHandler`                                         | Base class for every trigger handler, with bypass for data loads | NFR-004, NFR-005 |
| `FieldOpsSettings` + `FieldOps_Setting__mdt`             | Configurable values with documented defaults                     | ADR-007          |
| `Service_Region_Setting__mdt`                            | Business hours and time zone per service region                  | ADR-008          |
| `FieldOpsLogger` + `Log_Event__e` + `Application_Log__c` | Error logging that survives rollbacks; also callable from Flows  | FR-GEN-061       |
| `ApplicationLogPurgeJob`                                 | Deletes logs older than the retention period, daily at 02:00     | FR-GEN-061       |

### Writing a trigger

```apex
trigger WorkOrderTrigger on Work_Order__c(before insert, before update, after update) {
  new WorkOrderTriggerHandler().run();
}

public with sharing class WorkOrderTriggerHandler extends TriggerHandler {
  protected override void beforeInsert() {
    // logic, bulk-safe: no SOQL or DML inside loops
  }
}
```

Bypass a handler during a data load: `TriggerHandler.bypass('WorkOrderTriggerHandler');`

### Logging

```apex
try {
  // ...
} catch (Exception ex) {
  FieldOpsLogger.error('WorkOrderService.close', ex, workOrder.Id);
  throw ex;
}
```

In Flows, add the **FieldOps 360: Write Log** action to fault paths.

## Modules

| Module     | Requirements             | Main components                                                                                                                                                                                                                                                          |
| ---------- | ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| Customers  | FR-CUS-001 to FR-CUS-005 | Account record type `Customer`, customer and contact fields, `CustomerContactService` (one primary contact per customer), duplicate rule `FO360_Customer_Duplicate`                                                                                                      |
| Properties | FR-PRO-001 to FR-PRO-004 | `Property__c`, `Service_Location__c` (three levels), `ServiceLocationService` (hierarchy rules), `propertyMap` Lightning component, permission `FO360_Move_Property_Customer`                                                                                            |
| Assets     | FR-AST-001 to FR-AST-004 | `Equipment__c` (asset number `AST-`, warranty status), `EquipmentService` (serial number unique per manufacturer), Decommission flow and permission `FO360_Decommission_Asset`                                                                                           |
| Requests   | FR-REQ-001 to FR-REQ-007 | `Maintenance_Request__c` (Private, `REQ-` number), `MaintenanceRequestService` (defaults, customer from property, status model), `requestActions` component and `MaintenanceRequestActions` (review, approve, reject, cancel), roles and sharing rules SR-001 and SR-004 |

Test data for every module comes from `FieldOpsTestData`. It saves setup records in system mode and lets them past duplicate alerts, so tests check business rules, not the running user's access.

## Access model

Users get exactly one permission set group for their persona. Capability permission sets are added to the groups as each module is delivered. See [User Roles & Permissions](https://github.com/MuhammadMudassarYounas/fieldops-documentation/tree/main/docs/permissions).

| Group                        | Persona                     |
| ---------------------------- | --------------------------- |
| `FO360_System_Administrator` | UR-001 System Administrator |
| `FO360_Operations_Manager`   | UR-002 Operations Manager   |
| `FO360_Service_Coordinator`  | UR-003 Service Coordinator  |
| `FO360_Field_Technician`     | UR-004 Field Technician     |
| `FO360_Vendor_Manager`       | UR-006 Vendor Manager       |
| `FO360_Finance_Manager`      | UR-007 Finance Manager      |

## Org setup

Do these once in every org before the first deployment:

1. **Allow deployments while Apex jobs are scheduled.** Without it, every deployment fails once the log purge job is scheduled, because Salesforce locks classes that scheduled jobs use. In a development org, `scripts/org-setup` sets it (see below); in a client org, tick Setup → Deployment Settings → _Allow deployments of components when corresponding Apex jobs are pending or in progress_ with the client's approval.
2. **Page layouts for your profiles.** The deployment assigns `Account-FO360 Customer Layout` (Customer record type) and `Contact-FO360 Contact Layout` to the System Administrator profile only. Assign them to the profiles your FieldOps users have. FieldOps 360 does not change other profiles' layouts.

The deployment does not change org-wide settings such as standard picklist values. The Customer record type shows a subset of the standard Industry values.

### Development org: setup, test users and demo data

```bash
# Org settings and the "FO360 Platform User" profile (no data access of its own)
sf project deploy start --metadata-dir scripts/org-setup --target-org fieldops

# One test user per persona, each with one FO360 permission set group (no emails are sent)
sf apex run --file scripts/apex/create-test-users.apex --target-org fieldops

# Fictional customers, contacts, properties and locations; safe to run again
sf apex run --file scripts/apex/sample-data.apex --target-org fieldops
```

Sign in as a test user with **Login As** (Setup → Users). Never run these scripts in a client's production org.

## Local development

Requirements: Salesforce CLI, Node.js 20+, and Java 11+ (used by Prettier to format Apex).

```bash
npm ci                    # install tools
npm run prettier:verify   # formatting check (same as CI)
npm run lint              # ESLint for Lightning components
npm test                  # Lightning component Jest tests

# Check-only deploy with all Apex tests (same as CI)
sf project deploy validate --source-dir force-app --target-org fieldops --test-level RunLocalTests

# Deploy, then run the one-time setup
sf project deploy start --source-dir force-app --target-org fieldops
sf apex run --file scripts/apex/post-deploy.apex --target-org fieldops
```

## Contributing

All changes reach `main` through a pull request. Each pull request must pass:

| Check                                         | Verifies                                                        |
| --------------------------------------------- | --------------------------------------------------------------- |
| Static checks (Prettier, ESLint, LWC Jest)    | Formatting, JavaScript lint, Lightning component tests          |
| Apex code analysis                            | No Critical or High findings from Salesforce Code Analyzer      |
| Validate deploy and Apex tests (fieldops org) | Check-only deploy succeeds, all Apex tests pass, coverage ≥ 75% |
| PR title format                               | Conventional Commits, e.g. `feat(req): add request approval`    |

Pull request descriptions list the requirement IDs they implement and the result of each acceptance criterion.
