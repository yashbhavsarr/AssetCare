@IsTest(SeeAllData=false)
private with sharing class AssetDeliveryControllerTest {
    @TestSetup
    static void prepareSales() {
        AssetDeliveryServiceTest.createSales();
    }

    @IsTest
    static void previewIsReadOnlyAndConfirmationRechecksEligibility() {
        System.runAs(AssetDeliveryServiceTest.operator()) {
            Id saleId = [SELECT Id FROM Opportunity WHERE Name = 'Main'].Id;
            Integer writes = Limits.getDmlStatements();
            AssetDeliveryPreview details = AssetDeliveryController.preview(saleId);
            Assert.areEqual(writes, Limits.getDmlStatements());
            Assert.areEqual('Main', details.opportunityName);
            Assert.areEqual('Delivery test customer', details.customerName);
            Assert.areEqual('Closed Won', details.stage);
            Assert.areEqual('Pending', details.deliveryStatus);
            Assert.areEqual(Date.today(), details.today);
            Assert.areEqual(3, details.unitCount);
            Assert.areEqual(2, details.lines.size());
            Assert.isNull(details.blocker);
            AssetDeliveryRequest input = new AssetDeliveryRequest();
            input.opportunityId = saleId;
            input.deliveryDate = details.today;
            input.lines = new List<AssetDeliveryLine>();
            for (OpportunityLineItem sold : details.lines) {
                Assert.isNotNull(sold.Product2.Name);
                Assert.isTrue(sold.Product2.Warranty_Months__c > 0);
                AssetDeliveryLine line = new AssetDeliveryLine();
                line.lineId = sold.Id;
                line.serialNumbers = new List<String>{'A-' + sold.Id};
                if (sold.Quantity == 2) {
                    line.serialNumbers.add('B-' + sold.Id);
                }
                input.lines.add(line);
            }
            AssetDeliveryResult outcome = AssetDeliveryController.confirm(input);
            Assert.areEqual(3, outcome.assetIds.size());
            AssetDeliveryPreview delivered = AssetDeliveryController.preview(saleId);
            Assert.areEqual('Delivered', delivered.deliveryStatus);
            Assert.isTrue(delivered.blocker.contains('already confirmed'));
            try {
                AssetDeliveryController.confirm(input);
                Assert.fail('Expected rejection of a stale preview.');
            } catch (AuraHandledException ex) {
                Assert.isTrue(ex.getMessage().contains('already confirmed'));
            }
            Assert.areEqual(3, [SELECT COUNT() FROM Asset]);
        }
    }

    @IsTest
    static void blocksOpenAndEmptySales() {
        System.runAs(AssetDeliveryServiceTest.operator()) {
            Opportunity openSale = [SELECT Id FROM Opportunity WHERE Name = 'Other'];
            AssetDeliveryPreview details = AssetDeliveryController.preview(openSale.Id);
            Assert.areEqual('Prospecting', details.stage);
            Assert.areEqual(1, details.unitCount);
            Assert.isTrue(details.blocker.contains('Closed Won'));
            delete [SELECT Id FROM OpportunityLineItem WHERE OpportunityId = :openSale.Id];
            details = AssetDeliveryController.preview(openSale.Id);
            Assert.areEqual(0, details.unitCount);
            Assert.isTrue(details.lines.isEmpty());
            Assert.isNotNull(details.blocker);
        }
    }

    @IsTest
    static void rejectsUnauthorizedRequests() {
        Id saleId = [SELECT Id FROM Opportunity WHERE Name = 'Main'].Id;
        User unassigned = new User(Username='denied.' + Crypto.getRandomInteger() + '@example.invalid',
            Email='denied@example.invalid', Alias='denied', LastName='Unassigned',
            ProfileId=UserInfo.getProfileId(), TimeZoneSidKey='GMT', LocaleSidKey='en_US',
            EmailEncodingKey='UTF-8', LanguageLocaleKey='en_US');
        System.runAs(unassigned) {
            try {
                AssetDeliveryController.preview(saleId);
                Assert.fail('Preview must require delivery authorization.');
            } catch (AuraHandledException ex) {
                Assert.isTrue(ex.getMessage().contains('permission set'));
            }
            try {
                AssetDeliveryController.confirm(null);
                Assert.fail('Confirmation must require delivery authorization.');
            } catch (AuraHandledException ex) {
                Assert.isTrue(ex.getMessage().contains('permission set'));
            }
        }
    }

    @IsTest
    static void returnsSafeErrorsForBadInput() {
        System.runAs(AssetDeliveryServiceTest.operator()) {
            try {
                AssetDeliveryController.preview(null);
                Assert.fail('Missing record ID.');
            } catch (AuraHandledException ex) {
                Assert.areEqual('Select an opportunity.', ex.getMessage());
            }
            AssetDeliveryRequest input = new AssetDeliveryRequest();
            input.opportunityId = [SELECT Id FROM Opportunity WHERE Name='Main'].Id;
            input.deliveryDate = Date.today().addDays(1);
            try {
                AssetDeliveryController.confirm(input);
                Assert.fail('Future delivery date.');
            } catch (AuraHandledException ex) {
                Assert.isTrue(ex.getMessage().contains('delivery date'));
            }
            Assert.areEqual(0, [SELECT COUNT() FROM Asset]);
        }
    }
}
