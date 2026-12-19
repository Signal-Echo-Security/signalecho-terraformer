(() => {
  const database = "signalecho_dev";
  const collection = "public_alert_feed";
  const role = "signalecho_dev_alert_projection";
  const actions = ["find", "insert", "update"];

  if (db.getName() !== database) {
    throw new Error("Select the reserved signalecho_dev database before applying grants.");
  }

  const currentRole = db.getRole(role, { showPrivileges: true });
  if (currentRole) {
    const [privilege] = currentRole.privileges;
    const matches = currentRole.roles.length === 0 && currentRole.privileges.length === 1 &&
      privilege.resource.db === database && privilege.resource.collection === collection &&
      [...privilege.actions].sort().join(",") === actions.join(",");
    if (!matches) throw new Error("The existing projection role has unexpected privileges.");
  }

  const [existingCollection] = db.getCollectionInfos({ name: collection });
  if (existingCollection && existingCollection.type !== "collection") {
    throw new Error("The projection target must be an ordinary collection.");
  }
  if (!existingCollection) db.createCollection(collection);

  if (!currentRole) {
    db.createRole({ role, privileges: [{ resource: { db: database, collection }, actions }], roles: [] });
  }

  print("The Signal Echo development projection role is ready.");
})();
