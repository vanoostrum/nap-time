#if DEBUG
  import CloudKit
  import NapTimeStore
  import OSLog

  /// Fills the development CloudKit schema from the model, once, for `--init-cloudkit-schema` (ADR 0011). The store
  /// runs the model call off the main actor. Then it adds the record type `cloudkit.share`, which the model call does
  /// not add (CRAFT-81). A Release build has no code for it. Theo reads the result in the Xcode console.
  @MainActor
  enum CloudKitSchemaRun {
    private nonisolated static let logger = Logger(subsystem: "nl.clearblocks.naptime", category: "FamilyStore")

    static func fill(_ store: FamilyStore) async {
      logger.info("Initializing the CloudKit schema")
      do {
        try await store.initializeCloudKitSchema()
      } catch is CancellationError {
        return
      } catch {
        logger.failure("The CloudKit schema did not initialize", error: error)
        return
      }
      if await addShareRecordType() {
        logger.info("The CloudKit schema is initialized")
      }
    }

    /// Saves a throwaway zone-wide share in its own zone `SchemaInit` of the private database, then deletes the zone,
    /// which deletes the share. CloudKit adds `cloudkit.share` to the development schema only when a share is saved.
    /// It never touches the Core Data zones. Returns true when the share was saved.
    private nonisolated static func addShareRecordType() async -> Bool {
      let database = CKContainer(identifier: FamilyStore.cloudKitContainerIdentifier).privateCloudDatabase
      let zone = CKRecordZone(zoneName: "SchemaInit")
      var shareSaved = false
      do {
        // Saving a zone that an earlier, stopped run left behind succeeds too.
        let zones = try await database.modifyRecordZones(saving: [zone], deleting: [])
        _ = try zones.saveResults[zone.zoneID]?.get()
        let share = CKShare(recordZoneID: zone.zoneID)
        let records = try await database.modifyRecords(saving: [share], deleting: [])
        _ = try records.saveResults[share.recordID]?.get()
        shareSaved = true
      } catch is CancellationError {
        return false
      } catch {
        logger.failure("The share record type was not added", error: error)
      }
      do {
        let zones = try await database.modifyRecordZones(saving: [], deleting: [zone.zoneID])
        try zones.deleteResults[zone.zoneID]?.get()
      } catch is CancellationError {
        return shareSaved
      } catch {
        logger.failure("The zone SchemaInit was not deleted", error: error)
      }
      return shareSaved
    }
  }
#endif
