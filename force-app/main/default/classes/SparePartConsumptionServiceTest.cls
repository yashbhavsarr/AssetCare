@IsTest(SeeAllData=false)
public with sharing class SparePartConsumptionServiceTest {
    public static User consumer() {
        User operator = TechnicianAssignmentServiceTest.operator(true);
        System.runAs(new User(Id=UserInfo.getUserId())) {
            insert new PermissionSetAssignment(AssigneeId=operator.Id,
                PermissionSetId=[SELECT Id FROM PermissionSet WHERE Name='AssetCare_Spare_Part_Consumption'].Id);
        }
        return operator;
    }

    private static Product2 part(String code, Integer stock) {
        return new Product2(Name=code, ProductCode=code, Item_Type__c='Spare Part',
            Stock_Quantity__c=stock, Warranty_Months__c=0, IsActive=true);
    }

    @TestSetup
    static void setup() {
        createFixtures();
    }

    public static void createFixtures() {
        TechnicianAssignmentServiceTest.createFixtures();
        System.runAs(consumer()) {
            Id technician = [SELECT Id FROM Technician__c WHERE Technician_Code__c='A'].Id;
            List<Case> repairs = [SELECT Id FROM Case WHERE Subject IN ('Covered','Approved')];
            for (Case repair : repairs) {
                TechnicianAssignmentService.confirm(repair.Id, technician);
                repair.Status = 'In Repair';
            }
            update repairs;
            Id book = Test.getStandardPricebookId();
            update new Pricebook2(Id=book, IsActive=true);
            List<Product2> products = new List<Product2>{
                part('FILTER', 10), part('VALVE', 6), part('EMPTY', 0),
                part('MISSING', 10), part('INACTIVE', 10), part('NO-PRICE', 10)
            };
            insert products;
            List<PricebookEntry> prices = new List<PricebookEntry>();
            for (Product2 product : products) {
                if (product.ProductCode != 'MISSING') {
                    prices.add(new PricebookEntry(Product2Id=product.Id, Pricebook2Id=book,
                        UnitPrice=product.ProductCode == 'VALVE' ? 15.75 : 7.25,
                        IsActive=product.ProductCode != 'NO-PRICE'));
                }
            }
            insert prices;
            update new Product2(Id=products[4].Id, IsActive=false);
        }
    }

    private static Id ticket(String subject) {
        return [SELECT Id FROM Case WHERE Subject=:subject].Id;
    }

    private static Id product(String code) {
        return [SELECT Id FROM Product2 WHERE ProductCode=:code].Id;
    }

    private static SparePartLine line(Id productId, Decimal quantity) {
        SparePartLine input = new SparePartLine();
        input.productId = productId;
        input.quantity = quantity;
        return input;
    }

    private static void reject(Id caseId, String requestId, List<SparePartLine> lines, String expected) {
        try {
            SparePartConsumptionService.consume(caseId, requestId, lines);
            Assert.fail('Expected failure: ' + expected);
        } catch (SparePartConsumptionService.ConsumptionException ex) {
            Assert.isTrue(ex.getMessage().contains(expected), ex.getMessage());
        }
    }

    @IsTest
    static void postsSnapshotAndAggregatesRepeatedProducts() {
        System.runAs(consumer()) {
            Id caseId = ticket('Covered');
            Id filter = product('FILTER');
            Id valve = product('VALVE');
            Test.startTest();
            List<SparePartPreview> options = SparePartConsumptionService.preview(caseId);
            Assert.areEqual(2, options.size());
            Assert.areEqual(filter, options[0].productId);
            Assert.areEqual('FILTER', options[0].code);
            Assert.areEqual(10, options[0].stock);
            Assert.areEqual(7.25, options[0].unitPrice);
            List<Id> ids = SparePartConsumptionService.consume(caseId, ' req-01 ',
                new List<SparePartLine>{line(filter, 1), line(valve, 2), line(filter, 2)});
            Test.stopTest();
            Assert.areEqual(2, ids.size());
            PricebookEntry changed = [SELECT Id FROM PricebookEntry WHERE Product2Id=:filter];
            changed.UnitPrice = 12;
            update changed;
            List<Spare_Part_Usage__c> saved = [
                SELECT Case__c, Product__c, Quantity__c, Unit_Price__c, Line_Total__c,
                    Request_Id__c, Consumption_Key__c, Product__r.Stock_Quantity__c
                FROM Spare_Part_Usage__c WHERE Id IN :ids ORDER BY Product__r.ProductCode
            ];
            Assert.areEqual(2, saved.size());
            Assert.areEqual(caseId, saved[0].Case__c);
            Assert.areEqual(filter, saved[0].Product__c);
            Assert.areEqual('REQ-01', saved[0].Request_Id__c);
            Assert.areNotEqual(saved[0].Consumption_Key__c, saved[1].Consumption_Key__c);
            Assert.areEqual(3, saved[0].Quantity__c);
            Assert.areEqual(7.25, saved[0].Unit_Price__c);
            Assert.areEqual(21.75, saved[0].Line_Total__c);
            Assert.areEqual(7, saved[0].Product__r.Stock_Quantity__c);
            Assert.areEqual(31.50, saved[1].Line_Total__c);
            Assert.areEqual(4, saved[1].Product__r.Stock_Quantity__c);
            Assert.areEqual('In Repair', [SELECT Status FROM Case WHERE Id=:caseId].Status);
        }
    }

    @IsTest
    static void blocksReplayAndDirectWrites() {
        System.runAs(consumer()) {
            Id first = ticket('Covered');
            Id second = ticket('Approved');
            Id filter = product('FILTER');
            Id valve = product('VALVE');
            List<SparePartLine> lines = new List<SparePartLine>{line(filter, 2)};
            Id usageId = SparePartConsumptionService.consume(first, 'abc', lines)[0];
            reject(first, ' ABC ', lines, 'already been used');
            reject(second, 'Abc', new List<SparePartLine>{line(valve, 1)}, 'already been used');
            Spare_Part_Usage__c forged = new Spare_Part_Usage__c(Case__c=first, Product__c=filter,
                Quantity__c=1, Unit_Price__c=7.25, Request_Id__c='NEW', Consumption_Key__c='NEW:1');
            Assert.isFalse(Database.insert(forged, false).isSuccess());
            Assert.isFalse(Database.update(new Spare_Part_Usage__c(Id=usageId, Quantity__c=1), false).isSuccess());
            Assert.isFalse(Database.delete(new Spare_Part_Usage__c(Id=usageId), false).isSuccess());
            Assert.isFalse(Database.delete(new Product2(Id=filter), false).isSuccess());
            Assert.areEqual(1, [SELECT COUNT() FROM Spare_Part_Usage__c]);
            Assert.areEqual(8, [SELECT Stock_Quantity__c FROM Product2 WHERE Id=:filter].Stock_Quantity__c);
            Assert.areEqual(6, [SELECT Stock_Quantity__c FROM Product2 WHERE Id=:valve].Stock_Quantity__c);
        }
    }

    @IsTest
    static void rejectsInvalidRequestsAndPreservesStock() {
        System.runAs(consumer()) {
            Id target = ticket('Covered');
            Id filter = product('FILTER');
            Id valve = product('VALVE');
            List<SparePartLine> valid = new List<SparePartLine>{line(filter, 1)};
            reject(ticket('New'), 'r', valid, 'In Repair');
            reject(null, 'r', valid, 'repair case');
            reject(target, ' ', valid, 'request ID');
            reject(target, 'r', null, '1 to 200');
            reject(target, 'r', new List<SparePartLine>{null}, 'product');
            for (Decimal quantity : new List<Decimal>{null, 0, -1, 1.5}) {
                reject(target, 'r', new List<SparePartLine>{line(filter, quantity)}, 'positive whole');
            }
            reject(target, 'r', new List<SparePartLine>{line(filter, 1), line(valve, 4), line(valve, 3)}, 'Insufficient');
            reject(target, 'r', new List<SparePartLine>{line(product('EMPTY'), 1)}, 'Insufficient');
            reject(target, 'r', new List<SparePartLine>{line(product('INACTIVE'), 1)}, 'active spare');
            reject(target, 'r', new List<SparePartLine>{line(product('MISSING'), 1)}, 'standard price');
            reject(target, 'r', new List<SparePartLine>{line(product('NO-PRICE'), 1)}, 'standard price');
            Id equipment = [SELECT Id FROM Product2 WHERE Item_Type__c='Equipment'].Id;
            reject(target, 'r', new List<SparePartLine>{line(equipment, 1)}, 'active spare');
            Assert.areEqual(0, [SELECT COUNT() FROM Spare_Part_Usage__c]);
            Assert.areEqual(10, [SELECT Stock_Quantity__c FROM Product2 WHERE Id=:filter].Stock_Quantity__c);
            Assert.areEqual(6, [SELECT Stock_Quantity__c FROM Product2 WHERE Id=:valve].Stock_Quantity__c);
        }
    }

    @IsTest
    static void totalsAcrossRequestsAndProtectsCharges() {
        System.runAs(consumer()) {
            Id covered = ticket('Covered');
            Id approved = ticket('Approved');
            Id filter = product('FILTER');
            Id valve = product('VALVE');
            Test.startTest();
            SparePartConsumptionService.consume(covered, 'first', new List<SparePartLine>{line(filter, 2)});
            SparePartConsumptionService.consume(covered, 'second', new List<SparePartLine>{line(valve, 1)});
            SparePartConsumptionService.consume(approved, 'third', new List<SparePartLine>{line(filter, 1)});
            Test.stopTest();
            Case repair = [SELECT Total_Parts_Cost__c, Customer_Charge__c FROM Case WHERE Id=:covered];
            Assert.areEqual(30.25, repair.Total_Parts_Cost__c);
            Assert.areEqual(0, repair.Customer_Charge__c);
            repair = [SELECT Total_Parts_Cost__c, Customer_Charge__c FROM Case WHERE Id=:approved];
            Assert.areEqual(7.25, repair.Total_Parts_Cost__c);
            Assert.areEqual(100, repair.Customer_Charge__c);
            Assert.isNull([SELECT Customer_Charge__c FROM Case WHERE Subject='New'].Customer_Charge__c);
            Database.SaveResult forged = Database.update(new Case(Id=covered, Total_Parts_Cost__c=1), false);
            Assert.isFalse(forged.isSuccess());
            Assert.isTrue(forged.getErrors()[0].getMessage().contains('Total Parts Cost'));
        }
    }

    @IsTest
    static void rollsBackUsageWhenBalanceUpdateFails() {
        System.runAs(consumer()) {
            Id filter = product('FILTER');
            Id valve = product('VALVE');
            Id target = ticket('Covered');
            Spare_Part_Usage__c usage = new Spare_Part_Usage__c(Case__c=target, Product__c=filter,
                Quantity__c=1, Unit_Price__c=7.25, Request_Id__c='ROLLBACK', Consumption_Key__c='ROLLBACK:1');
            try {
                SparePartConsumptionService.post(new List<Spare_Part_Usage__c>{usage},
                    new List<Product2>{new Product2(Id=filter, Stock_Quantity__c=9),
                        new Product2(Id=valve, Stock_Quantity__c=-1)});
                Assert.fail('Negative stock should roll back the transaction.');
            } catch (SparePartConsumptionService.ConsumptionException ex) {
                Assert.isTrue(ex.getMessage().contains('rolled back'));
                Assert.areEqual(0, [SELECT Total_Parts_Cost__c FROM Case WHERE Id=:target].Total_Parts_Cost__c);
            }
            Assert.areEqual(0, [SELECT COUNT() FROM Spare_Part_Usage__c]);
            Assert.areEqual(10, [SELECT Stock_Quantity__c FROM Product2 WHERE Id=:filter].Stock_Quantity__c);
        }
    }

    @IsTest
    static void deniesUnassignedUsers() {
        Id target = ticket('Covered');
        System.runAs(TechnicianAssignmentServiceTest.operator(true)) {
            reject(target, 'r', null, 'Consumption access');
            try {
                SparePartConsumptionService.preview(target);
                Assert.fail('Preview should require permission.');
            } catch (SparePartConsumptionService.ConsumptionException ex) {
                Assert.isTrue(ex.getMessage().contains('Consumption access'));
            }
        }
    }

    @IsTest
    static void postsTwoHundredPartsInOneTransaction() {
        System.runAs(consumer()) {
            Id target = ticket('Approved');
            Id book = Test.getStandardPricebookId();
            List<Product2> parts = new List<Product2>();
            for (Integer i=0; i<200; i++) {
                parts.add(part('PART-' + i, 1));
            }
            insert parts;
            List<PricebookEntry> entries = new List<PricebookEntry>();
            List<SparePartLine> lines = new List<SparePartLine>();
            for (Product2 part : parts) {
                entries.add(new PricebookEntry(Pricebook2Id=book, Product2Id=part.Id, UnitPrice=5, IsActive=true));
                lines.add(line(part.Id, 1));
            }
            insert entries;
            Test.startTest();
            List<Id> ids = SparePartConsumptionService.consume(target, 'bulk', lines);
            Test.stopTest();
            Assert.areEqual(200, ids.size());
            Assert.areEqual(200, [SELECT COUNT() FROM Spare_Part_Usage__c WHERE Case__c=:target]);
            Assert.areEqual(200, [SELECT COUNT() FROM Product2 WHERE Id IN :parts AND Stock_Quantity__c=0]);
            lines.add(line(parts[0].Id, 1));
            reject(target, 'too many', lines, '1 to 200');
        }
    }
}
