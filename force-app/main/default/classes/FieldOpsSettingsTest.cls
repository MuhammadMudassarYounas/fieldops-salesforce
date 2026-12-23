@IsTest
private class FieldOpsSettingsTest {
  @IsTest
  static void returnsConfiguredValues() {
    FieldOpsSettings.settings = new FieldOps_Setting__mdt(
      Request_Auto_Close_Days__c = 5,
      SLA_At_Risk_Percent__c = 80,
      SLA_Check_Interval_Minutes__c = 30,
      Receipt_Limit__c = 250.50,
      Default_Lead_Time_Days__c = 21,
      Default_Max_Jobs__c = 8,
      Warranty_Expiring_Days__c = 45,
      Log_Retention_Days__c = 30
    );

    Assert.areEqual(
      5,
      FieldOpsSettings.requestAutoCloseDays(),
      'Auto-close days'
    );
    Assert.areEqual(80, FieldOpsSettings.slaAtRiskPercent(), 'At-risk percent');
    Assert.areEqual(
      30,
      FieldOpsSettings.slaCheckIntervalMinutes(),
      'SLA check interval'
    );
    Assert.areEqual(250.50, FieldOpsSettings.receiptLimit(), 'Receipt limit');
    Assert.areEqual(21, FieldOpsSettings.defaultLeadTimeDays(), 'Lead time');
    Assert.areEqual(8, FieldOpsSettings.defaultMaxJobsPerDay(), 'Max jobs');
    Assert.areEqual(
      45,
      FieldOpsSettings.warrantyExpiringDays(),
      'Warranty window'
    );
    Assert.areEqual(30, FieldOpsSettings.logRetentionDays(), 'Log retention');
  }

  @IsTest
  static void usesDocumentedDefaultsWhenRecordIsMissing() {
    FieldOpsSettings.settings = new FieldOps_Setting__mdt();

    Assert.areEqual(
      3,
      FieldOpsSettings.requestAutoCloseDays(),
      'Default auto-close days'
    );
    Assert.areEqual(
      75,
      FieldOpsSettings.slaAtRiskPercent(),
      'Default at-risk percent'
    );
    Assert.areEqual(
      15,
      FieldOpsSettings.slaCheckIntervalMinutes(),
      'Default SLA check interval'
    );
    Assert.areEqual(
      100,
      FieldOpsSettings.receiptLimit(),
      'Default receipt limit'
    );
    Assert.areEqual(
      14,
      FieldOpsSettings.defaultLeadTimeDays(),
      'Default lead time'
    );
    Assert.areEqual(
      6,
      FieldOpsSettings.defaultMaxJobsPerDay(),
      'Default max jobs'
    );
    Assert.areEqual(
      60,
      FieldOpsSettings.warrantyExpiringDays(),
      'Default warranty window'
    );
    Assert.areEqual(
      90,
      FieldOpsSettings.logRetentionDays(),
      'Default log retention'
    );
  }

  @IsTest
  static void readsTheDeployedDefaultRecord() {
    FieldOps_Setting__mdt deployed = FieldOps_Setting__mdt.getInstance(
      FieldOpsSettings.DEFAULT_RECORD
    );
    Assert.isNotNull(deployed, 'The Default settings record must be deployed');
    Assert.areEqual(
      deployed.Log_Retention_Days__c.intValue(),
      FieldOpsSettings.logRetentionDays(),
      'Reads Default'
    );
  }
}
