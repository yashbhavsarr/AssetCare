public with sharing class SparePartConsumptionController {
    @AuraEnabled
    public static List<SparePartPreview> preview(Id caseId) {
        try {
            return SparePartConsumptionService.preview(caseId);
        } catch (SparePartConsumptionService.ConsumptionException ex) {
            AuraHandledException error = new AuraHandledException(ex.getMessage());
            error.setMessage(ex.getMessage());
            throw error;
        }
    }

    @AuraEnabled
    public static Map<String, Object> consume(Id caseId, String requestId, List<SparePartLine> lines) {
        try {
            return new Map<String, Object>{
                'usageIds' => SparePartConsumptionService.consume(caseId, requestId, lines)
            };
        } catch (SparePartConsumptionService.ConsumptionException ex) {
            // A returned rejection is distinct from a lost response or transport failure.
            return new Map<String, Object>{'rejection' => ex.getMessage()};
        }
    }
}
