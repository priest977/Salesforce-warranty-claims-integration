public with sharing class VehicleWarrantySyncQueueable implements Queueable, Database.AllowsCallouts {

    private Set<Id> vehicleIds;

    public VehicleWarrantySyncQueueable(Set<Id> vehicleIds) {
        this.vehicleIds = vehicleIds;
    }

    public void execute(QueueableContext context) {
        if (vehicleIds == null || vehicleIds.isEmpty()) {
            return;
        }

        // 1. Latest Vehicle data fetch karein
        List<Vehicle_Asset__c> vehicles = [
            SELECT Id, Name, VIN_Number__c, Warranty_Status__c, Warranty_Expiry_Date__c
            FROM Vehicle_Asset__c
            WHERE Id IN :vehicleIds
        ];

        if (vehicles.isEmpty()) {
            return;
        }

        // 2. Clean JSON Payload taiyar karein (Wrapper Class use karke)
        List<VehiclePayload> payloadList = new List<VehiclePayload>();
        for (Vehicle_Asset__c v : vehicles) {
            payloadList.add(new VehiclePayload(v));
        }
        String jsonBody = JSON.serialize(payloadList);

        // 3. HTTP REST Callout using Named Credential (Zero hard-coded URLs)
        HttpRequest req = new HttpRequest();
        req.setEndpoint('callout:ERP_Sync_Endpoint/post');
        req.setMethod('POST');
        req.setHeader('Content-Type', 'application/json');
        req.setTimeout(12000); // 12 seconds timeout
        req.setBody(jsonBody);

        Http http = new Http();
        List<Vehicle_Asset__c> vehiclesToUpdate = new List<Vehicle_Asset__c>();
        List<Integration_Log__c> logsToInsert = new List<Integration_Log__c>();

        try {
            HttpResponse res = http.send(req);

            if (res.getStatusCode() >= 200 && res.getStatusCode() < 300) {
                // Success: Mark all vehicles as Synced
                for (Vehicle_Asset__c v : vehicles) {
                    vehiclesToUpdate.add(new Vehicle_Asset__c(
                        Id = v.Id,
                        ERP_Sync_Status__c = 'Synced'
                    ));
                }
            } else {
                // HTTP Error (e.g., 400, 500)
                handleFailure(vehicles, 'HTTP Error ' + res.getStatusCode() + ': ' + res.getBody(), jsonBody, vehiclesToUpdate, logsToInsert);
            }
        } catch (Exception ex) {
            // Network / Timeout Exception
            handleFailure(vehicles, 'Callout Exception: ' + ex.getMessage(), jsonBody, vehiclesToUpdate, logsToInsert);
        }

        // 4. Update Sync Status & Insert Error Logs
        if (!vehiclesToUpdate.isEmpty()) {
            // Note: ERP_Sync_Status__c update hone se CDC dobara fire hoga, par hum CDC trigger mein
            // sirf Warranty_Status__c change filter karenge, isliye infinite loop nahi banega!
            update vehiclesToUpdate;
        }
        if (!logsToInsert.isEmpty()) {
            insert logsToInsert;
        }
    }

    private void handleFailure(
        List<Vehicle_Asset__c> vehicles,
        String errorMsg,
        String payload,
        List<Vehicle_Asset__c> vehiclesToUpdate,
        List<Integration_Log__c> logsToInsert
    ) {
        for (Vehicle_Asset__c v : vehicles) {
            vehiclesToUpdate.add(new Vehicle_Asset__c(
                Id = v.Id,
                ERP_Sync_Status__c = 'Failed'
            ));
            logsToInsert.add(new Integration_Log__c(
                Job_Name__c = 'VehicleWarrantySyncQueueable',
                Record_Id__c = v.Id,
                Error_Message__c = errorMsg,
                Payload__c = payload
            ));
        }
    }

    // Inner Wrapper Class for structured JSON serialization
    public class VehiclePayload {
        public String salesforceId;
        public String vinNumber;
        public String warrantyStatus;
        public Date expiryDate;

        public VehiclePayload(Vehicle_Asset__c v) {
            this.salesforceId = v.Id;
            this.vinNumber = v.VIN_Number__c;
            this.warrantyStatus = v.Warranty_Status__c;
            this.expiryDate = v.Warranty_Expiry_Date__c == null ? null : v.Warranty_Expiry_Date__c.date();
        }
    }
}