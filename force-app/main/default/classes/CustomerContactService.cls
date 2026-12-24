/**
 * Keeps exactly one active Primary contact on every customer (VR-CUS-001, FR-CUS-002.2).
 *
 * - Marking a contact Primary removes the Primary role from the customer's previous primary
 *   contact, so the primary contact can be changed in a single save.
 * - A save is blocked when it would leave a customer with active contacts but no active primary
 *   contact, for example when the primary contact is made inactive, moved or deleted.
 * - Only contacts of Customer record type accounts are checked; other contacts in the org are
 *   left alone.
 *
 * Queries and the demotion update run in system mode: the rule must count every contact of the
 * customer, including ones the current user cannot see.
 */
public with sharing class CustomerContactService {
  @TestVisible
  private static final String ROLE_PRIMARY = 'Primary';
  private static final String CUSTOMER_RECORD_TYPE = 'Customer';
  private static final String ROLE_SEPARATOR = ';';

  /** After insert, update and undelete of contacts. `oldById` is null for insert and undelete. */
  public static void afterSave(
    List<Contact> contacts,
    Map<Id, Contact> oldById
  ) {
    Set<Id> customerIds = customerAccountIds(accountIdsOf(contacts, oldById));
    if (customerIds.isEmpty()) {
      return;
    }
    Map<Id, Contact> promotedByAccount = findPromoted(
      contacts,
      oldById,
      customerIds
    );
    demotePreviousPrimaries(
      promotedByAccount,
      new Map<Id, Contact>(contacts).keySet()
    );
    requirePrimary(contacts, oldById, customerIds);
  }

  /** After delete of contacts. */
  public static void afterDelete(List<Contact> deleted) {
    Set<Id> customerIds = customerAccountIds(accountIdsOf(deleted, null));
    if (!customerIds.isEmpty()) {
      requirePrimary(deleted, null, customerIds);
    }
  }

  @TestVisible
  private static Boolean isActivePrimary(Contact contact) {
    return contact.Active__c == true && roles(contact).contains(ROLE_PRIMARY);
  }

  private static Set<String> roles(Contact contact) {
    return String.isBlank(contact.Contact_Roles__c)
      ? new Set<String>()
      : new Set<String>(contact.Contact_Roles__c.split(ROLE_SEPARATOR));
  }

  private static Set<Id> accountIdsOf(
    List<Contact> contacts,
    Map<Id, Contact> oldById
  ) {
    Set<Id> accountIds = new Set<Id>();
    for (Contact contact : contacts) {
      accountIds.add(contact.AccountId);
      if (oldById != null) {
        accountIds.add(oldById.get(contact.Id).AccountId);
      }
    }
    accountIds.remove(null);
    return accountIds;
  }

  private static Set<Id> customerAccountIds(Set<Id> accountIds) {
    if (accountIds.isEmpty()) {
      return new Set<Id>();
    }
    return new Map<Id, Account>(
        [
          SELECT Id
          FROM Account
          WHERE
            Id IN :accountIds
            AND RecordType.DeveloperName = :CUSTOMER_RECORD_TYPE
          WITH SYSTEM_MODE
        ]
      )
      .keySet();
  }

  /**
   * Contacts that became the active primary contact of a customer in this save, by account.
   * A contact is rejected when the same save already holds another primary contact of that
   * customer, whether that one is new or was primary before.
   */
  private static Map<Id, Contact> findPromoted(
    List<Contact> contacts,
    Map<Id, Contact> oldById,
    Set<Id> customerIds
  ) {
    List<Contact> newPrimaries = new List<Contact>();
    Set<Id> accountsKeepingPrimary = new Set<Id>();
    for (Contact contact : contacts) {
      if (
        !customerIds.contains(contact.AccountId) || !isActivePrimary(contact)
      ) {
        continue;
      }
      if (wasPrimaryOfSameCustomer(contact, oldById)) {
        accountsKeepingPrimary.add(contact.AccountId);
      } else {
        newPrimaries.add(contact);
      }
    }

    Map<Id, Contact> promotedByAccount = new Map<Id, Contact>();
    for (Contact contact : newPrimaries) {
      if (
        accountsKeepingPrimary.contains(contact.AccountId) ||
        promotedByAccount.containsKey(contact.AccountId)
      ) {
        contact.addError(System.Label.FO360_Error_One_Primary_Per_Save);
      } else {
        promotedByAccount.put(contact.AccountId, contact);
      }
    }
    return promotedByAccount;
  }

  /** True when the contact was already the active primary contact of the same customer. */
  private static Boolean wasPrimaryOfSameCustomer(
    Contact contact,
    Map<Id, Contact> oldById
  ) {
    Contact previous = oldById == null ? null : oldById.get(contact.Id);
    return previous != null &&
      isActivePrimary(previous) &&
      previous.AccountId == contact.AccountId;
  }

  /**
   * Removes the Primary role from each customer's previous primary contact. Contacts in the
   * current save (`savedIds`) are never demoted: a second Primary in one save is already rejected.
   */
  private static void demotePreviousPrimaries(
    Map<Id, Contact> promotedByAccount,
    Set<Id> savedIds
  ) {
    if (promotedByAccount.isEmpty()) {
      return;
    }
    Set<Id> accountIds = promotedByAccount.keySet();
    List<Contact> toDemote = new List<Contact>();
    for (Contact previous : [
      SELECT Id, Name, AccountId, Contact_Roles__c
      FROM Contact
      WHERE
        AccountId IN :accountIds
        AND Id NOT IN :savedIds
        AND Active__c = TRUE
        AND Contact_Roles__c INCLUDES ('Primary')
      WITH SYSTEM_MODE
    ]) {
      Set<String> remaining = roles(previous);
      remaining.remove(ROLE_PRIMARY);
      if (remaining.isEmpty()) {
        promotedByAccount.get(previous.AccountId)
          .addError(
            String.format(
              System.Label.FO360_Error_Previous_Primary_Has_No_Role,
              new List<String>{ previous.Name }
            )
          );
        continue;
      }
      toDemote.add(
        new Contact(
          Id = previous.Id,
          Contact_Roles__c = String.join(
            new List<String>(remaining),
            ROLE_SEPARATOR
          )
        )
      );
    }
    if (toDemote.isEmpty()) {
      return;
    }
    // Duplicate rules that only alert would otherwise block this automatic update.
    Database.DMLOptions options = new Database.DMLOptions();
    options.DuplicateRuleHeader.allowSave = true;
    try {
      Database.update(toDemote, options, AccessLevel.SYSTEM_MODE);
    } catch (DmlException ex) {
      FieldOpsLogger.error(
        'CustomerContactService.demotePreviousPrimaries',
        ex
      );
      for (Contact promoted : promotedByAccount.values()) {
        promoted.addError(ex.getDmlMessage(0));
      }
    }
  }

  /** Blocks the save when a customer would have active contacts but no active primary contact. */
  private static void requirePrimary(
    List<Contact> contacts,
    Map<Id, Contact> oldById,
    Set<Id> customerIds
  ) {
    Map<Id, Integer> activeCount = countByAccount(
      [
        SELECT AccountId, COUNT(Id) total
        FROM Contact
        WHERE AccountId IN :customerIds AND Active__c = TRUE
        WITH SYSTEM_MODE
        GROUP BY AccountId
      ]
    );
    Map<Id, Integer> primaryCount = countByAccount(
      [
        SELECT AccountId, COUNT(Id) total
        FROM Contact
        WHERE
          AccountId IN :customerIds
          AND Active__c = TRUE
          AND Contact_Roles__c INCLUDES ('Primary')
        WITH SYSTEM_MODE
        GROUP BY AccountId
      ]
    );
    Set<Id> missingPrimary = new Set<Id>();
    for (Id accountId : activeCount.keySet()) {
      if (!primaryCount.containsKey(accountId)) {
        missingPrimary.add(accountId);
      }
    }
    if (missingPrimary.isEmpty()) {
      return;
    }
    for (Contact contact : contacts) {
      Id previousAccountId = oldById == null
        ? null
        : oldById.get(contact.Id).AccountId;
      if (
        missingPrimary.contains(contact.AccountId) ||
        missingPrimary.contains(previousAccountId)
      ) {
        contact.addError(System.Label.FO360_Error_Primary_Contact_Required);
      }
    }
  }

  private static Map<Id, Integer> countByAccount(List<AggregateResult> rows) {
    Map<Id, Integer> counts = new Map<Id, Integer>();
    for (AggregateResult row : rows) {
      counts.put((Id) row.get('AccountId'), (Integer) row.get('total'));
    }
    return counts;
  }
}
