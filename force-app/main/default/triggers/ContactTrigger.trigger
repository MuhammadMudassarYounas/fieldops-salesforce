/**
 * The only trigger on Contact. Logic lives in ContactTriggerHandler.
 */
trigger ContactTrigger on Contact(
  after insert,
  after update,
  after delete,
  after undelete
) {
  new ContactTriggerHandler().run();
}
