@IsTest(SeeAllData=false)
private with sharing class AssetDeliveryGuardTest {
    @IsTest
    static void normalizesBulkInsertsAndUpdates() {
        Account customer = new Account(Name='Serial test customer');
        insert customer;
        List<Asset> units = new List<Asset>();
        for (Integer i = 0; i < 200; i++) {
            units.add(new Asset(Name='Unit ' + i, AccountId=customer.Id,
                SerialNumber='  a-' + i + ' ', Serial_Key__c='caller input'));
        }
        Test.startTest();
        insert units;
        for (Integer i = 0; i < units.size(); i++) {
            units[i].SerialNumber = ' b-' + i + ' ';
            units[i].Serial_Key__c = 'forged';
        }
        update units;
        Test.stopTest();
        for (Asset unit : [SELECT SerialNumber, Serial_Key__c FROM Asset]) {
            Assert.areEqual(unit.SerialNumber.trim().toUpperCase(), unit.Serial_Key__c);
        }
        Assert.areEqual(200, [SELECT COUNT() FROM Asset WHERE Serial_Key__c LIKE 'B-%']);
        Assert.isFalse(Database.insert(new Asset(Name='Blank', AccountId=customer.Id, SerialNumber=' '), false).isSuccess());
        Assert.isFalse(Database.insert(new Asset(Name='Duplicate', AccountId=customer.Id, SerialNumber=' B-0 '), false).isSuccess());
        delete units;
        Assert.areEqual(0, [SELECT COUNT() FROM Asset]);
    }

    @IsTest
    static void protectsDeliveredSalesAndAssets() {
        Account customer = new Account(Name='Guard customer');
        insert customer;
        Id book = Test.getStandardPricebookId();
        Product2 product = new Product2(Name='Equipment', Item_Type__c='Equipment', IsActive=true, Warranty_Months__c=12);
        insert product;
        PricebookEntry price = new PricebookEntry(Pricebook2Id=book, Product2Id=product.Id, UnitPrice=100, IsActive=true);
        insert price;
        Opportunity sale = new Opportunity(Name='Guard sale', StageName='Prospecting', AccountId=customer.Id,
            CloseDate=Date.today(), Pricebook2Id=book);
        insert sale;
        OpportunityLineItem line = new OpportunityLineItem(OpportunityId=sale.Id, Quantity=1, UnitPrice=100, PricebookEntryId=price.Id);
        insert line;
        sale.StageName = 'Closed Won';
        update sale;
        Assert.isFalse(Database.update(new Opportunity(Id=sale.Id, Delivery_Date__c=Date.today()), false).isSuccess());
        Assert.isFalse(Database.update(new Opportunity(Id=sale.Id, Delivery_Status__c='Delivered',
            Delivery_Date__c=Date.today()), false).isSuccess());
        Assert.isFalse(Database.insert(new Asset(Name='Forged', AccountId=customer.Id, SerialNumber='Fake',
            Sales_Opportunity__c=sale.Id, Sales_Line__c=line.Id), false).isSuccess());

        System.runAs(AssetDeliveryServiceTest.operator()) {
            AssetDeliveryLine item = new AssetDeliveryLine();
            item.lineId = line.Id;
            item.serialNumbers = new List<String>{'UNIT-1'};
            AssetDeliveryRequest input = new AssetDeliveryRequest();
            input.opportunityId = sale.Id;
            input.deliveryDate = Date.today();
            input.lines = new List<AssetDeliveryLine>{item};
            Test.startTest();
            Id unitId = AssetDeliveryService.confirm(input).assetIds[0];
            Assert.isFalse(Database.update(new Opportunity(Id=sale.Id, Delivery_Status__c='Pending'), false).isSuccess());
            Assert.isFalse(Database.update(new Opportunity(Id=sale.Id, Delivery_Date__c=Date.today().addDays(-1)), false).isSuccess());
            Assert.isFalse(Database.delete(sale, false).isSuccess());
            Assert.isFalse(Database.update(new OpportunityLineItem(Id=line.Id, Quantity=2), false).isSuccess());
            Assert.isFalse(Database.delete(line, false).isSuccess());
            Assert.isFalse(Database.insert(new OpportunityLineItem(OpportunityId=sale.Id, PricebookEntryId=price.Id,
                Quantity=1, UnitPrice=100), false).isSuccess());
            Assert.isFalse(Database.update(new Asset(Id=unitId, Sales_Line__c=null), false).isSuccess());
            Assert.isFalse(Database.update(new Asset(Id=unitId, Warranty_End_Date__c=Date.today().addMonths(24)), false).isSuccess());
            Assert.isFalse(Database.update(new Asset(Id=unitId, SerialNumber='Changed'), false).isSuccess());
            Assert.isFalse(Database.delete(new Asset(Id=unitId), false).isSuccess());
            update new Asset(Id=unitId, Description='Service notes', Serial_Key__c='forged');
            Test.stopTest();
            Asset saved = [SELECT Serial_Key__c, Sales_Line__c, Warranty_End_Date__c FROM Asset WHERE Id=:unitId];
            Assert.areEqual('UNIT-1', saved.Serial_Key__c);
            Assert.areEqual(line.Id, saved.Sales_Line__c);
            Assert.areEqual(Date.today().addMonths(12), saved.Warranty_End_Date__c);
            Assert.areEqual(1, [SELECT COUNT() FROM OpportunityLineItem WHERE OpportunityId=:sale.Id]);
        }
    }
}
