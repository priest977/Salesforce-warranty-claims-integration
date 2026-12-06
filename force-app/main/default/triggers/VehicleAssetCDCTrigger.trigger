trigger VehicleAssetCDCTrigger on Vehicle_Asset__ChangeEvent (after insert) {

    Set<Id> vehicleIdsToSync = new Set<Id>();

    for (Vehicle_Asset__ChangeEvent event : Trigger.new) {
        EventBus.ChangeEventHeader header = event.ChangeEventHeader;

        // 1. Check Change Type: CREATE ya UPDATE par sync karna hai
        if (header.changeType == 'CREATE') {
            for (String recordId : header.getRecordIds()) {
                vehicleIdsToSync.add((Id) recordId);
            }
        } else if (header.changeType == 'UPDATE') {
            // 2. Sirf tabhi sync karein jab 'Warranty_Status__c' change hua ho!
            // Isse infinite loop bhi rukta hai jab Queueable 'ERP_Sync_Status__c' update karta hai.
            if (header.changedFields != null && header.changedFields.contains('Warranty_Status__c')) {
                for (String recordId : header.getRecordIds()) {
                    vehicleIdsToSync.add((Id) recordId);
                }
            }
        }
    }

    // 3. Enqueue Asynchronous Callout Job
    if (!vehicleIdsToSync.isEmpty()) {
        // Governor Limit Check: Ek transaction mein max 50 Queueable jobs enqueue ho sakte hain
        if (Limits.getQueueableJobs() < Limits.getLimitQueueableJobs()) {
            System.enqueueJob(new VehicleWarrantySyncQueueable(vehicleIdsToSync));
        }
    }
}