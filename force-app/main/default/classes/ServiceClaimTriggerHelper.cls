public with sharing class ServiceClaimTriggerHelper {

    // Recursion rokne ke liye static Set (Static Boolean se better)
    private static Set<Id> processedClaimIds = new Set<Id>();

    /**
     * BEFORE INSERT & BEFORE UPDATE:
     * 1. Parent Vehicle ki Warranty Active hai ya nahi check karein
     * 2. Custom Metadata se Part Code ki Max Claim Limit check karein
     */
    public static void validateClaims(List<Service_Claim__c> newClaims, Map<Id, Service_Claim__c> oldClaimMap) {
        Set<Id> vehicleIds = new Set<Id>();

        for (Service_Claim__c claim : newClaims) {
            if (claim.Vehicle_Asset__c != null) {
                vehicleIds.add(claim.Vehicle_Asset__c);
            }
        }

        // 1. Bulkified SOQL: Saare parent vehicles ek hi query mein le aayein
        Map<Id, Vehicle_Asset__c> vehicleMap = new Map<Id, Vehicle_Asset__c>();
        if (!vehicleIds.isEmpty()) {
            vehicleMap = new Map<Id, Vehicle_Asset__c>([
                SELECT Id, Warranty_Status__c, Warranty_Expiry_Date__c
                FROM Vehicle_Asset__c
                WHERE Id IN :vehicleIds
            ]);
        }

        // 2. Custom Metadata Load: ZERO SOQL Queries consumed!
        Map<String, Part_Catalog_Mapping__mdt> partConfigMap = new Map<String, Part_Catalog_Mapping__mdt>();
        for (Part_Catalog_Mapping__mdt config : Part_Catalog_Mapping__mdt.getAll().values()) {
            if (config.Is_Active__c && String.isNotBlank(config.Part_Code__c)) {
                partConfigMap.put(config.Part_Code__c.toUpperCase(), config);
            }
        }

        // 3. Validation Loop (No SOQL, No DML inside loop)
        for (Service_Claim__c claim : newClaims) {
            // Check A: Warranty Status Validation
            Vehicle_Asset__c parentVehicle = vehicleMap.get(claim.Vehicle_Asset__c);
            if (parentVehicle != null && parentVehicle.Warranty_Status__c != 'Active') {
                claim.addError('Claim cannot be processed because Vehicle Warranty is ' + parentVehicle.Warranty_Status__c + '.');
            }

            // Check B: Part Limit Validation via Custom Metadata
            if (String.isNotBlank(claim.Part_Code__c) && claim.Claim_Amount__c != null) {
                Part_Catalog_Mapping__mdt partRule = partConfigMap.get(claim.Part_Code__c.toUpperCase());
                if (partRule == null) {
                    claim.Part_Code__c.addError('Invalid or Inactive Part Code.');
                } else if (claim.Claim_Amount__c > partRule.Max_Allowed_Claim_Amount__c) {
                    claim.Claim_Amount__c.addError(
                        'Claim amount (' + claim.Claim_Amount__c + ') exceeds max allowed limit of ' + partRule.Max_Allowed_Claim_Amount__c
                    );
                }
            }
        }
    }

    /**
     * AFTER INSERT, AFTER UPDATE, AFTER DELETE:
     * Parent Vehicle par Approved Claims ka total count update karein
     */
    public static void updateApprovedClaimCount(List<Service_Claim__c> claimList, Map<Id, Service_Claim__c> oldClaimMap) {
        Set<Id> affectedVehicleIds = new Set<Id>();

        for (Service_Claim__c claim : claimList) {
            // Recursion check: Agar yeh record is transaction mein pehle process ho chuka hai toh skip karein
            if (Trigger.isUpdate && processedClaimIds.contains(claim.Id)) {
                continue;
            }

            if (Trigger.isInsert || Trigger.isDelete) {
                if (claim.Approval_Status__c == 'Approved' && claim.Vehicle_Asset__c != null) {
                    affectedVehicleIds.add(claim.Vehicle_Asset__c);
                }
            } else if (Trigger.isUpdate) {
                Service_Claim__c oldClaim = oldClaimMap.get(claim.Id);
                // Sirf tabhi parent update karein jab Status ya Parent Vehicle change hua ho
                if (claim.Approval_Status__c != oldClaim.Approval_Status__c || claim.Vehicle_Asset__c != oldClaim.Vehicle_Asset__c) {
                    if (claim.Vehicle_Asset__c != null) affectedVehicleIds.add(claim.Vehicle_Asset__c);
                    if (oldClaim.Vehicle_Asset__c != null) affectedVehicleIds.add(oldClaim.Vehicle_Asset__c);
                    processedClaimIds.add(claim.Id);
                }
            }
        }

        if (affectedVehicleIds.isEmpty()) {
            return;
        }

        // AggregateResult SOQL se har Vehicle ke Approved claims count karein
        Map<Id, Integer> vehicleToCountMap = new Map<Id, Integer>();
        for (AggregateResult ar : [
            SELECT Vehicle_Asset__c vId, COUNT(Id) totalApproved
            FROM Service_Claim__c
            WHERE Vehicle_Asset__c IN :affectedVehicleIds
            AND Approval_Status__c = 'Approved'
            GROUP BY Vehicle_Asset__c
        ]) {
            vehicleToCountMap.put((Id) ar.get('vId'), (Integer) ar.get('totalApproved'));
        }

        List<Vehicle_Asset__c> vehiclesToUpdate = new List<Vehicle_Asset__c>();
        for (Id vId : affectedVehicleIds) {
            Integer countVal = vehicleToCountMap.containsKey(vId) ? vehicleToCountMap.get(vId) : 0;
            vehiclesToUpdate.add(new Vehicle_Asset__c(
                Id = vId,
                Total_Claims_Count__c = countVal
            ));
        }

        if (!vehiclesToUpdate.isEmpty()) {
            update vehiclesToUpdate;
        }
    }
}