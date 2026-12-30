public with sharing class AssetDeliveryController {
    @AuraEnabled
    public static AssetDeliveryPreview preview(Id opportunityId) {
        try {
            return AssetDeliveryService.preview(opportunityId);
        } catch (AssetDeliveryService.DeliveryException ex) {
            throw handled(ex.getMessage());
        } catch (Exception ex) {
            throw handled('Unable to load delivery details. Check your access and reopen the action.');
        }
    }

    @AuraEnabled
    public static AssetDeliveryResult confirm(AssetDeliveryRequest request) {
        try {
            return AssetDeliveryService.confirm(request);
        } catch (AssetDeliveryService.DeliveryException ex) {
            throw handled(ex.getMessage());
        } catch (Exception ex) {
            throw handled('Unable to confirm delivery. Refresh the opportunity before trying again.');
        }
    }

    private static AuraHandledException handled(String message) {
        AuraHandledException error = new AuraHandledException(message);
        error.setMessage(message);
        return error;
    }
}
