public with sharing class WarrantyExpiryScheduler implements Schedulable {

    private Integer batchSize;

    // Default constructor (Default batch size = 200)
    public WarrantyExpiryScheduler() {
        this.batchSize = 200;
    }

    // Overloaded constructor taaki custom batch size pass kar sakein
    public WarrantyExpiryScheduler(Integer customBatchSize) {
        this.batchSize = (customBatchSize != null && customBatchSize > 0 && customBatchSize <= 2000) 
            ? customBatchSize 
            : 200;
    }

    public void execute(SchedulableContext sc) {
        WarrantyExpiryBatch batchJob = new WarrantyExpiryBatch();
        Database.executeBatch(batchJob, this.batchSize);
    }
}