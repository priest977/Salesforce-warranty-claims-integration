@RestResource(urlMapping='/v1/vehicleRegistration/*')
global with sharing class VehicleRegistrationRestService {

    /**
     * HTTP POST Endpoint: /services/apexrest/v1/vehicleRegistration
     * External Dealer Portal se nested JSON receive karke Vehicle (Upsert) aur Claim (Insert) karta hai.
     */
    @HttpPost
    global static void registerVehicleAndClaim() {
        RestRequest req = RestContext.request;
        RestResponse res = RestContext.response;
        res.addHeader('Content-Type', 'application/json');

        // Transaction Savepoint: Agar child fail ho toh parent bhi rollback ho sake
        Savepoint sp = Database.setSavepoint();

        try {
            // 1. Incoming JSON body read aur deserialize karein
            String requestBody = req.requestBody.toString();
            if (String.isBlank(requestBody)) {
                sendResponse(res, 400, false, 'Request body cannot be empty.', null);
                return;
            }

            RegistrationRequest payload = (RegistrationRequest) JSON.deserialize(requestBody, RegistrationRequest.class);

            // 2. Mandatory Field Validation
            if (String.isBlank(payload.vinNumber)) {
                sendResponse(res, 400, false, 'vinNumber is required for vehicle upsert.', null);
                return;
            }

            // 3. Parent Vehicle Prepare Karein (Using External ID: VIN_Number__c)
            Vehicle_Asset__c vehicle = new Vehicle_Asset__c(
                VIN_Number__c = payload.vinNumber,
                Warranty_Status__c = String.isNotBlank(payload.warrantyStatus) ? payload.warrantyStatus : 'Active',
                Warranty_Expiry_Date__c = payload.expiryDate != null ? payload.expiryDate : Date.today().addYears(2)
            );

            // Upsert via External ID (Duplicate prevention!)
            Database.UpsertResult upsertRes = Database.upsert(vehicle, Vehicle_Asset__c.Fields.VIN_Number__c, false);

            if (!upsertRes.isSuccess()) {
                String err = upsertRes.getErrors()[0].getMessage();
                sendResponse(res, 400, false, 'Vehicle Upsert Failed: ' + err, null);
                return;
            }

            Id createdClaimId = null;

            // 4. Agar Payload mein Initial Claim bhi aaya hai, toh use insert karein
            if (payload.initialClaim != null) {
                Service_Claim__c claim = new Service_Claim__c(
                    Vehicle_Asset__c = vehicle.Id, // Upsert ke baad vehicle.Id automatically populate ho jaati hai
                    Claim_Type__c = payload.initialClaim.claimType,
                    Part_Code__c = payload.initialClaim.partCode,
                    Claim_Amount__c = payload.initialClaim.claimAmount,
                    Approval_Status__c = 'Submitted'
                );

                // Note: Yahan Stage 1 ka ServiceClaimTrigger automatically fire hoga aur limits check karega!
                Database.SaveResult claimRes = Database.insert(claim, false);

                if (!claimRes.isSuccess()) {
                    // Rollback parent vehicle upsert taaki partial data na bache
                    Database.rollback(sp);
                    String claimErr = claimRes.getErrors()[0].getMessage();
                    sendResponse(res, 422, false, 'Claim Validation Failed (Transaction Rolled Back): ' + claimErr, null);
                    return;
                }
                createdClaimId = claim.Id;
            }

            // 5. Success Response (201 Created / 200 OK)
            Map<String, Object> resultData = new Map<String, Object>{
                'vehicleId' => vehicle.Id,
                'vinNumber' => vehicle.VIN_Number__c,
                'operation' => upsertRes.isCreated() ? 'INSERTED' : 'UPDATED',
                'claimId' => createdClaimId
            };
            sendResponse(res, upsertRes.isCreated() ? 201 : 200, true, 'Registration processed successfully.', resultData);

        } catch (JSONException jex) {
            Database.rollback(sp);
            sendResponse(res, 400, false, 'Invalid JSON Format: ' + jex.getMessage(), null);
        } catch (Exception ex) {
            Database.rollback(sp);
            // Unexpected error ko Integration_Log__c mein capture karein
            insert new Integration_Log__c(
                Job_Name__c = 'VehicleRegistrationRestService',
                Error_Message__c = ex.getMessage() + ' | Stack: ' + ex.getStackTraceString(),
                Payload__c = req.requestBody != null ? req.requestBody.toString() : ''
            );
            sendResponse(res, 500, false, 'Internal Server Error: ' + ex.getMessage(), null);
        }
    }

    private static void sendResponse(RestResponse res, Integer statusCode, Boolean isSuccess, String msg, Map<String, Object> data) {
        res.statusCode = statusCode;
        ApiResponse respObj = new ApiResponse(isSuccess, msg, data);
        res.responseBody = Blob.valueOf(JSON.serialize(respObj));
    }

    // Request & Response Wrapper Classes
    global class RegistrationRequest {
        public String vinNumber;
        public String warrantyStatus;
        public Date expiryDate;
        public ClaimWrapper initialClaim;
    }

    global class ClaimWrapper {
        public String claimType;
        public String partCode;
        public Decimal claimAmount;
    }

    global class ApiResponse {
        public Boolean success;
        public String message;
        public Map<String, Object> data;

        public ApiResponse(Boolean success, String message, Map<String, Object> data) {
            this.success = success;
            this.message = message;
            this.data = data;
        }
    }
}