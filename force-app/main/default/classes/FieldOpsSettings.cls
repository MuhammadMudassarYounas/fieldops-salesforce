/**
 * Read access to FieldOps 360 configuration (ADR-007).
 *
 * Values come from the `Default` record of FieldOps_Setting__mdt. If that record is missing,
 * the documented defaults are used, so the application never fails because of missing configuration.
 */
public inherited sharing class FieldOpsSettings {
  @TestVisible
  private static final String DEFAULT_RECORD = 'Default';

  @TestVisible
  private static FieldOps_Setting__mdt settings {
    get {
      if (settings == null) {
        settings = FieldOps_Setting__mdt.getInstance(DEFAULT_RECORD);
      }
      return settings;
    }
    set;
  }

  /** FR-REQ-008.2 Days after Resolved before a request closes automatically. Default 3. */
  public static Integer requestAutoCloseDays() {
    return toInteger(settings?.Request_Auto_Close_Days__c, 3);
  }

  /** FR-SLA-004.1 Percent of allowed time after which a request is At risk. Default 75. */
  public static Integer slaAtRiskPercent() {
    return toInteger(settings?.SLA_At_Risk_Percent__c, 75);
  }

  /** FR-SLA-004.2 Minutes between SLA status checks. Default 15. */
  public static Integer slaCheckIntervalMinutes() {
    return toInteger(settings?.SLA_Check_Interval_Minutes__c, 15);
  }

  /** FR-EXP-001.3 Expense amount above which a receipt is required. Default 100. */
  public static Decimal receiptLimit() {
    return settings?.Receipt_Limit__c != null ? settings.Receipt_Limit__c : 100;
  }

  /** FR-PM-004.1 Default plan lead time in days. Default 14. */
  public static Integer defaultLeadTimeDays() {
    return toInteger(settings?.Default_Lead_Time_Days__c, 14);
  }

  /** FR-TEC-003.3 Default maximum open jobs per technician per day. Default 6. */
  public static Integer defaultMaxJobsPerDay() {
    return toInteger(settings?.Default_Max_Jobs__c, 6);
  }

  /** FR-AST-004.2 Days before warranty end when the status shows Expiring. Default 60. */
  public static Integer warrantyExpiringDays() {
    return toInteger(settings?.Warranty_Expiring_Days__c, 60);
  }

  /** FR-GEN-061 Days that application logs are kept. Default 90. */
  public static Integer logRetentionDays() {
    return toInteger(settings?.Log_Retention_Days__c, 90);
  }

  private static Integer toInteger(Decimal value, Integer defaultValue) {
    return value != null ? value.intValue() : defaultValue;
  }
}
