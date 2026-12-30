@IsTest(SeeAllData=false)
public with sharing class AssetDeliveryServiceTest {
    @TestSetup
    static void prepareSales() {
        createSales();
    }

    public static void createSales() {
        Account customer = new Account(Name='Delivery test customer');
        insert customer;
        Id book = Test.getStandardPricebookId();
        List<Product2> products = new List<Product2>{
            new Product2(Name='Compressor', IsActive=true, Item_Type__c='Equipment', Warranty_Months__c=1),
            new Product2(Name='Pump', IsActive=true, Item_Type__c='Equipment', Warranty_Months__c=12)
        };
        insert products;
        List<PricebookEntry> prices = new List<PricebookEntry>();
        for (Product2 product : products) {
            prices.add(new PricebookEntry(Pricebook2Id=book, Product2Id=product.Id, UnitPrice=100, IsActive=true));
        }
        insert prices;
        List<Opportunity> sales = new List<Opportunity>();
        for (String name : new List<String>{'Main', 'Other'}) {
            sales.add(new Opportunity(Name=name, AccountId=customer.Id, StageName='Prospecting',
                CloseDate=Date.newInstance(2025, 1, 15), Pricebook2Id=book));
        }
        insert sales;
        insert new List<OpportunityLineItem>{
            new OpportunityLineItem(OpportunityId=sales[0].Id, PricebookEntryId=prices[0].Id, Quantity=2, UnitPrice=100),
            new OpportunityLineItem(OpportunityId=sales[0].Id, PricebookEntryId=prices[1].Id, Quantity=1, UnitPrice=100),
            new OpportunityLineItem(OpportunityId=sales[1].Id, PricebookEntryId=prices[0].Id, Quantity=1, UnitPrice=100)
        };
        sales[0].StageName = 'Closed Won';
        update sales[0];
    }

    public static User operator() {
        User operator = new User(
            Username = 'delivery.' + System.now().getTime() + '.' + Crypto.getRandomInteger() + '@example.invalid',
            Email = 'delivery@example.invalid', Alias = 'deliv', LastName = 'Delivery operator',
            ProfileId = UserInfo.getProfileId(), TimeZoneSidKey = 'GMT', LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US'
        );
        System.runAs(new User(Id=UserInfo.getUserId())) {
            insert operator;
            insert new PermissionSetAssignment(AssigneeId=operator.Id,
                PermissionSetId=[SELECT Id FROM PermissionSet WHERE Name='AssetCare_Delivery'].Id);
        }
        return operator;
    }

    private static AssetDeliveryRequest request() {
        AssetDeliveryRequest input = new AssetDeliveryRequest();
        input.opportunityId = [SELECT Id FROM Opportunity WHERE Name='Main'].Id;
        input.deliveryDate = Date.newInstance(2025, 1, 31);
        input.lines = new List<AssetDeliveryLine>();
        for (OpportunityLineItem line : [
            SELECT Id, Quantity FROM OpportunityLineItem WHERE OpportunityId=:input.opportunityId ORDER BY Quantity DESC
        ]) {
            AssetDeliveryLine item = new AssetDeliveryLine();
            item.lineId = line.Id;
            item.serialNumbers = line.Quantity == 2 ? new List<String>{'  ac-1 ', 'AC-2'} : new List<String>{'IP-1'};
            input.lines.add(item);
        }
        return input;
    }

    private static void reject(AssetDeliveryRequest input, String message) {
        try {
            AssetDeliveryService.confirm(input);
            Assert.fail('Expected rejection for ' + message);
        } catch (AssetDeliveryService.DeliveryException ex) {
            Assert.isTrue(ex.getMessage().contains(message), ex.getMessage());
        }
    }

    @IsTest
    static void deliversAllUnitsAndRejectsReplay() {
        System.runAs(operator()) {
            AssetDeliveryRequest input = request();
            Test.startTest();
            AssetDeliveryResult output = AssetDeliveryService.confirm(input);
            reject(input, 'already confirmed');
            Test.stopTest();
            Assert.areEqual(input.opportunityId, output.opportunityId);
            Assert.areEqual(input.deliveryDate, output.deliveryDate);
            Assert.areEqual(3, output.assetIds.size());
            Opportunity sale = [SELECT AccountId, CloseDate, Delivery_Status__c, Delivery_Date__c
                FROM Opportunity WHERE Id=:input.opportunityId];
            Assert.areEqual('Delivered', sale.Delivery_Status__c);
            Assert.areEqual(input.deliveryDate, sale.Delivery_Date__c);
            List<Asset> units = [SELECT AccountId, Product2Id, Quantity, SerialNumber, Serial_Key__c, PurchaseDate,
                Sales_Opportunity__c, Sales_Line__c, Sales_Line__r.Product2Id, Warranty_Start_Date__c, Warranty_End_Date__c
                FROM Asset ORDER BY Serial_Key__c];
            Assert.areEqual(3, units.size());
            Assert.areEqual('ac-1', units[0].SerialNumber);
            Assert.areEqual('AC-1', units[0].Serial_Key__c);
            Assert.areEqual('AC-2', units[1].Serial_Key__c);
            Assert.areEqual('IP-1', units[2].Serial_Key__c);
            for (Asset unit : units) {
                Assert.areEqual(sale.AccountId, unit.AccountId);
                Assert.areEqual(unit.Sales_Line__r.Product2Id, unit.Product2Id);
                Assert.areEqual(sale.Id, unit.Sales_Opportunity__c);
                Assert.areEqual(1, unit.Quantity);
                Assert.areEqual(sale.CloseDate, unit.PurchaseDate);
                Assert.areEqual(input.deliveryDate, unit.Warranty_Start_Date__c);
                Boolean pump = unit.Serial_Key__c == 'IP-1';
                Assert.areEqual(input.lines[pump ? 1 : 0].lineId, unit.Sales_Line__c);
                Assert.areEqual(pump ? Date.newInstance(2026, 1, 31) : Date.newInstance(2025, 2, 28),
                    unit.Warranty_End_Date__c);
            }
        }
    }

    @IsTest
    static void rejectsUnauthorizedCaller() {
        User unauthorized = new User(
            Username = 'denied.' + System.now().getTime() + '.' + Crypto.getRandomInteger() + '@example.invalid',
            Email = 'denied@example.invalid', Alias = 'denied', LastName = 'Unassigned operator',
            ProfileId = UserInfo.getProfileId(), TimeZoneSidKey = 'GMT', LocaleSidKey = 'en_US',
            EmailEncodingKey = 'UTF-8', LanguageLocaleKey = 'en_US'
        );
        AssetDeliveryRequest input = request();
        System.runAs(unauthorized) {
            reject(input, 'permission set');
        }
        Assert.areEqual(0, [SELECT COUNT() FROM Asset]);
    }

    @IsTest
    static void rejectsBadSaleAndDate() {
        System.runAs(operator()) {
            AssetDeliveryRequest input = request();
            reject(null, 'Select an opportunity');
            input.deliveryDate = null;
            reject(input, 'delivery date');
            input.deliveryDate = Date.today().addDays(1);
            reject(input, 'delivery date');
            input.deliveryDate = Date.today();
            input.opportunityId = [SELECT Id FROM Opportunity WHERE Name='Other'].Id;
            reject(input, 'Closed Won');
            input.opportunityId = [SELECT Id FROM Account LIMIT 1].Id;
            reject(input, 'Select an opportunity');
            Assert.areEqual(0, [SELECT COUNT() FROM Asset]);
        }
    }

    @IsTest
    static void rejectsMissingAndForeignLines() {
        System.runAs(operator()) {
            AssetDeliveryRequest input = request();
            AssetDeliveryLine second = input.lines.remove(1);
            reject(input, 'every sales line');
            input.lines.add(input.lines[0]);
            reject(input, 'exactly once');
            input.lines[1] = second;
            second.lineId = [SELECT Id FROM OpportunityLineItem WHERE Opportunity.Name='Other'].Id;
            reject(input, 'only sales lines');
            input.lines = null;
            reject(input, 'all sales lines');
        }
    }

    @IsTest
    static void rejectsInvalidSerialsAndCounts() {
        System.runAs(operator()) {
            AssetDeliveryRequest input = request();
            AssetDeliveryLine first = input.lines[0];
            first.serialNumbers = null;
            reject(input, 'one serial');
            first.serialNumbers = new List<String>{'AC-1'};
            reject(input, 'one serial');
            first.serialNumbers = new List<String>{'AC-1', 'AC-2', 'AC-3'};
            reject(input, 'one serial');
            first.serialNumbers = new List<String>{'AC-1', '  '};
            reject(input, 'nonblank');
            first.serialNumbers[1] = null;
            reject(input, 'nonblank');
            first.serialNumbers[1] = 'AC-1';
            reject(input, 'unique');
            first.serialNumbers[1] = 'AC-2';
            input.lines[1].serialNumbers[0] = ' ac-1 ';
            reject(input, 'unique');
            Assert.areEqual(0, [SELECT COUNT() FROM Asset]);
        }
    }

    @IsTest
    static void existingKeyRollsBackEntireDelivery() {
        System.runAs(operator()) {
            AssetDeliveryRequest input = request();
            insert new Asset(Name='Previously sold', AccountId=[SELECT Id FROM Account LIMIT 1].Id,
                SerialNumber=' ip-1 ', Serial_Key__c='IGNORED');
            reject(input, 'already registered');
            Assert.areEqual(1, [SELECT COUNT() FROM Asset]);
            Opportunity sale = [SELECT Delivery_Status__c, Delivery_Date__c FROM Opportunity WHERE Id=:input.opportunityId];
            Assert.areEqual('Pending', sale.Delivery_Status__c);
            Assert.isNull(sale.Delivery_Date__c);
        }
    }

    @IsTest
    static void enforcesUnitLimit() {
        System.runAs(operator()) {
            AssetDeliveryRequest input = request();
            OpportunityLineItem line = new OpportunityLineItem(Id=input.lines[0].lineId, Quantity=200);
            update line;
            reject(input, '200 units');
            line.Quantity = 199;
            update line;
            input.lines[0].serialNumbers.clear();
            for (Integer i = 0; i < 199; i++) {
                input.lines[0].serialNumbers.add('UNIT-' + i);
            }
            Test.startTest();
            AssetDeliveryResult output = AssetDeliveryService.confirm(input);
            Test.stopTest();
            Assert.areEqual(200, output.assetIds.size());
            Assert.areEqual(200, [SELECT COUNT() FROM Asset]);
        }
    }

    @IsTest
    static void rejectsIneligibleProductAfterSale() {
        System.runAs(operator()) {
            Product2 product = [SELECT Id FROM Product2 WHERE Name='Compressor'];
            product.Item_Type__c = 'Spare Part';
            product.Warranty_Months__c = 0;
            update product;
            reject(request(), 'Equipment');
        }
    }
}
