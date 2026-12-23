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
