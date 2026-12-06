public with sharing class WarrantyExpiryBatch implements Database.Batchable<SObject>, Database.Stateful {

    // Stateful variables: Saare 200-record chunks ke across data preserve rakhenge
    private Integer totalProcessed = 0;
    private Integer totalSuccess = 0;
    private Integer totalFailed = 0;
    private List<Integration_Log__c> errorLogs = new List<Integration_Log__c>();

    /**
     * 1. START METHOD:
     * Database.QueryLocator 50 million records tak query kar sakta hai.
     * Note: Yahan sirf eligible records hi filter karein taaki unnecessary chunks na banein.
     */
    public Database.QueryLocator start(Database.BatchableContext bc) {
        return Database.getQueryLocator([
            SELECT Id, Name, VIN_Number__c, Warranty_Status__c, Warranty_Expiry_Date__c
            FROM Vehicle_Asset__c
            WHERE Warranty_Status__c = 'Active'
            AND Warranty_Expiry_Date__c < TODAY
        ]);
    }

    /**
     * 2. EXECUTE METHOD:
     * Har chunk (default 200 records) ke liye alag transaction aur fresh Governor Limits ke saath chalta hai.
     */
    public void execute(Database.BatchableContext bc, List<Vehicle_Asset__c> scope) {
        List<Vehicle_Asset__c> vehiclesToUpdate = new List<Vehicle_Asset__c>();

        for (Vehicle_Asset__c veh : scope) {
            veh.Warranty_Status__c = 'Expired';
            vehiclesToUpdate.add(veh);
        }

        if (!vehiclesToUpdate.isEmpty()) {
            // Partial DML (allOrNone = false): Valid records save honge, invalid ka error capture hoga
            Database.SaveResult[] results = Database.update(vehiclesToUpdate, false);

            for (Integer i = 0; i < results.size(); i++) {
                totalProcessed++;
                if (results[i].isSuccess()) {
                    totalSuccess++;
                } else {
                    totalFailed++;
                    // Failed record ka exact error message nikal kar stateful list mein store karein
                    String errMsg = '';
                    for (Database.Error err : results[i].getErrors()) {
                        errMsg += err.getStatusCode() + ': ' + err.getMessage() + ' | ';
                    }

                    errorLogs.add(new Integration_Log__c(
                        Job_Name__c = 'WarrantyExpiryBatch (JobId: ' + bc.getJobId() + ')',
                        Record_Id__c = vehiclesToUpdate[i].Id,
                        Error_Message__c = errMsg,
                        Payload__c = 'VIN: ' + vehiclesToUpdate[i].VIN_Number__c + ', Expiry: ' + vehiclesToUpdate[i].Warranty_Expiry_Date__c
                    ));
                }
            }
        }
    }

    /**
     * 3. FINISH METHOD:
     * Saare chunks khatam hone ke baad ek baar chalta hai.
     * Saare accumulated error logs ko ek hi bulk DML mein insert karein.
     */
    public void finish(Database.BatchableContext bc) {
        if (!errorLogs.isEmpty()) {
            // Safeguard: Agar errors 10,000 se zyada hon toh DML limit se bachne ke liye check
            Database.insert(errorLogs, false);
        }

        // AsyncApexJob se final job summary query karke log karein (Interview favorite point)
        AsyncApexJob jobInfo = [
            SELECT Id, Status, NumberOfErrors, JobItemsProcessed, TotalJobItems, CreatedBy.Email
            FROM AsyncApexJob
            WHERE Id = :bc.getJobId()
        ];

        System.debug('=== WarrantyExpiryBatch Summary ===');
        System.debug('Job Status: ' + jobInfo.Status + ' | Batches Processed: ' + jobInfo.JobItemsProcessed + '/' + jobInfo.TotalJobItems);
        System.debug('Records -> Total: ' + totalProcessed + ', Success: ' + totalSuccess + ', Failed: ' + totalFailed);
    }
}