// FieldOps 360 — one-time setup after the first deployment to an org.
// Run with:  sf apex run --file scripts/apex/post-deploy.apex --target-org <alias>
// Safe to run again: each step checks whether it is already done.

// 1. Schedule the daily application log purge (FR-GEN-061).
if (
  [
    SELECT COUNT()
    FROM CronTrigger
    WHERE CronJobDetail.Name = 'FieldOps 360 - Application log purge'
  ] == 0
) {
  ApplicationLogPurgeJob.scheduleDaily();
  System.debug('Scheduled the application log purge.');
} else {
  System.debug('Application log purge is already scheduled.');
}

// 2. Give the running administrator the FieldOps 360 System Administrator group.
PermissionSetGroup adminGroup = [
  SELECT Id, Status
  FROM PermissionSetGroup
  WHERE DeveloperName = 'FO360_System_Administrator'
];
if (
  [
    SELECT COUNT()
    FROM PermissionSetAssignment
    WHERE
      AssigneeId = :UserInfo.getUserId()
      AND PermissionSetGroupId = :adminGroup.Id
  ] == 0
) {
  insert new PermissionSetAssignment(
    AssigneeId = UserInfo.getUserId(),
    PermissionSetGroupId = adminGroup.Id
  );
  System.debug('Assigned FO360_System_Administrator to the running user.');
} else {
  System.debug('Running user already has FO360_System_Administrator.');
}
