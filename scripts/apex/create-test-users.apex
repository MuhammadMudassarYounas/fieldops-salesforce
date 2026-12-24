// FieldOps 360 — creates one test user per persona in a development org. Needs the
// "FO360 Platform User" profile from scripts/org-setup. Run with:
//   sf apex run --file scripts/apex/create-test-users.apex --target-org fieldops
// Safe to run again: existing users are reused and only missing group assignments are added.
// Users get the "FO360 Platform User" profile (no data access), one FO360 permission set group and
// the FO360 role of the same name, which the sharing rules use (FO360-SEC-001 record access).

Map<String, List<String>> personas = new Map<String, List<String>>{
  'FO360_Operations_Manager' => new List<String>{
    'Omar',
    'Haddad',
    'Operations Manager'
  },
  'FO360_Service_Coordinator' => new List<String>{
    'Layla',
    'Mansour',
    'Service Coordinator'
  },
  'FO360_Field_Technician' => new List<String>{
    'Ravi',
    'Kumar',
    'Field Technician'
  },
  'FO360_Vendor_Manager' => new List<String>{
    'Fatima',
    'Noor',
    'Vendor Manager'
  },
  'FO360_Finance_Manager' => new List<String>{
    'Daniel',
    'Hughes',
    'Finance Manager'
  }
};
String domain = 'fo360.' + UserInfo.getOrganizationId().toLowerCase() + '.demo';
Id profileId = [SELECT Id FROM Profile WHERE Name = 'FO360 Platform User'].Id;

Map<String, Id> groupIds = new Map<String, Id>();
for (PermissionSetGroup g : [
  SELECT Id, DeveloperName
  FROM PermissionSetGroup
  WHERE DeveloperName IN :personas.keySet()
]) {
  groupIds.put(g.DeveloperName, g.Id);
}

Map<String, String> usernameByGroup = new Map<String, String>();
for (String groupName : personas.keySet()) {
  List<String> p = personas.get(groupName);
  usernameByGroup.put(
    groupName,
    (p[0] + '.' + p[1]).toLowerCase() + '@' + domain
  );
}
Map<String, User> existing = new Map<String, User>();
for (User u : [
  SELECT Id, Username
  FROM User
  WHERE Username IN :usernameByGroup.values()
]) {
  existing.put(u.Username, u);
}

// No welcome emails: the administrator signs in as these users with "Login As".
Database.DMLOptions noEmail = new Database.DMLOptions();
noEmail.EmailHeader.triggerUserEmail = false;

List<User> toCreate = new List<User>();
for (String groupName : personas.keySet()) {
  String username = usernameByGroup.get(groupName);
  if (existing.containsKey(username)) {
    continue;
  }
  List<String> p = personas.get(groupName);
  User u = new User(
    FirstName = p[0],
    LastName = p[1],
    Title = p[2],
    Username = username,
    Email = UserInfo.getUserEmail(),
    Alias = (p[0].left(1) + p[1]).left(8).toLowerCase(),
    CommunityNickname = (p[0] + '.' + p[1]).toLowerCase() + '.fo360',
    ProfileId = profileId,
    TimeZoneSidKey = 'Asia/Dubai',
    LocaleSidKey = 'en_GB',
    EmailEncodingKey = 'UTF-8',
    LanguageLocaleKey = 'en_US',
    // Feature licences are limited in developer orgs and FieldOps does not use them.
    UserPermissionsSFContentUser = false,
    UserPermissionsMarketingUser = false,
    UserPermissionsOfflineUser = false
  );
  u.setOptions(noEmail);
  toCreate.add(u);
}
insert toCreate;
for (User u : toCreate) {
  existing.put(u.Username, u);
}

// Each user gets the FieldOps 360 role named like their group. Existing users are updated too.
Map<String, Id> roleIds = new Map<String, Id>();
for (UserRole r : [
  SELECT Id, DeveloperName
  FROM UserRole
  WHERE DeveloperName IN :personas.keySet()
]) {
  roleIds.put(r.DeveloperName, r.Id);
}
List<User> roleChanges = new List<User>();
for (User u : [
  SELECT Id, Username, UserRoleId
  FROM User
  WHERE Username IN :usernameByGroup.values()
]) {
  for (String groupName : personas.keySet()) {
    Id roleId = roleIds.get(groupName);
    if (
      usernameByGroup.get(groupName) == u.Username &&
      roleId != null &&
      u.UserRoleId != roleId
    ) {
      roleChanges.add(new User(Id = u.Id, UserRoleId = roleId));
    }
  }
}
update roleChanges;

Set<String> assigned = new Set<String>();
for (PermissionSetAssignment a : [
  SELECT AssigneeId, PermissionSetGroupId
  FROM PermissionSetAssignment
  WHERE PermissionSetGroupId IN :groupIds.values()
]) {
  assigned.add(a.AssigneeId + ':' + a.PermissionSetGroupId);
}
List<PermissionSetAssignment> assignments = new List<PermissionSetAssignment>();
for (String groupName : personas.keySet()) {
  Id userId = existing.get(usernameByGroup.get(groupName)).Id;
  Id groupId = groupIds.get(groupName);
  if (!assigned.contains(userId + ':' + groupId)) {
    assignments.add(
      new PermissionSetAssignment(
        AssigneeId = userId,
        PermissionSetGroupId = groupId
      )
    );
  }
}
insert assignments;

System.debug(
  'Created ' +
    toCreate.size() +
    ' users, added ' +
    assignments.size() +
    ' group assignments and ' +
    roleChanges.size() +
    ' roles.'
);
for (String groupName : personas.keySet()) {
  System.debug(
    'USER ' +
      personas.get(groupName)[2] +
      ' = ' +
      usernameByGroup.get(groupName)
  );
}
