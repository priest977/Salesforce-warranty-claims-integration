public with sharing class ServiceClaimTriggerHandler {

    public static void handleBeforeInsert(List<Service_Claim__c> newList) {
        ServiceClaimTriggerHelper.validateClaims(newList, null);
    }

    public static void handleBeforeUpdate(List<Service_Claim__c> newList, Map<Id, Service_Claim__c> oldMap) {
        ServiceClaimTriggerHelper.validateClaims(newList, oldMap);
    }

    public static void handleAfterInsert(List<Service_Claim__c> newList) {
        ServiceClaimTriggerHelper.updateApprovedClaimCount(newList, null);
    }

    public static void handleAfterUpdate(List<Service_Claim__c> newList, Map<Id, Service_Claim__c> oldMap) {
        ServiceClaimTriggerHelper.updateApprovedClaimCount(newList, oldMap);
    }

    public static void handleAfterDelete(List<Service_Claim__c> oldList) {
        ServiceClaimTriggerHelper.updateApprovedClaimCount(oldList, null);
    }
}