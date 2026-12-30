public with sharing class TechnicianAssignmentController {
    @AuraEnabled
    public static TechnicianAssignmentPreview preview(Id caseId) {
        try {
            return TechnicianAssignmentService.preview(caseId);
        } catch (TechnicianAssignmentService.AssignmentException ex) {
            throw handled(ex.getMessage());
        } catch (Exception ex) {
            throw handled('Unable to load the case. Check access and try again.');
        }
    }

    @AuraEnabled
    public static TechnicianAssignmentResult confirm(Id caseId, Id technicianId) {
        try {
            return TechnicianAssignmentService.confirm(caseId, technicianId);
        } catch (TechnicianAssignmentService.AssignmentException ex) {
            throw handled(ex.getMessage());
        } catch (Exception ex) {
            throw handled('Unable to confirm assignment. Refresh the case before retrying.');
        }
    }

    private static AuraHandledException handled(String message) {
        AuraHandledException error = new AuraHandledException(message);
        error.setMessage(message);
        return error;
    }
}
