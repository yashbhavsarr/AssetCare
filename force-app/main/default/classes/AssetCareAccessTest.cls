@IsTest(SeeAllData=false)
private with sharing class AssetCareAccessTest {
    private static User operator(String role) {
        PermissionSetGroup groupRecord = [
            SELECT Id, Status FROM PermissionSetGroup WHERE DeveloperName = :('AssetCare_' + role)
        ];
        if (groupRecord.Status != 'Updated') {
            Test.calculatePermissionSetGroup(groupRecord.Id);
        }
        User person = new User(
            ProfileId=[SELECT Id FROM Profile WHERE Name='Minimum Access - Salesforce'].Id,
            Username=role + '.' + Crypto.getRandomLong() + '@example.invalid',
            Email='operator@example.invalid', Alias='acrole', LastName=role,
            TimeZoneSidKey='GMT', LocaleSidKey='en_US', EmailEncodingKey='UTF-8', LanguageLocaleKey='en_US'
        );
        System.runAs(new User(Id=UserInfo.getUserId())) {
            insert person;
            insert new PermissionSetAssignment(AssigneeId=person.Id, PermissionSetGroupId=groupRecord.Id);
        }
        return person;
    }

    private static void checkActions(Boolean delivery, Boolean authorization, Boolean assignment,
                                     Boolean repair, Boolean consumption) {
        Assert.areEqual(delivery, FeatureManagement.checkPermission('Confirm_Asset_Delivery'));
        Assert.areEqual(authorization, FeatureManagement.checkPermission('Manage_Repair_Authorization'));
        Assert.areEqual(assignment, FeatureManagement.checkPermission('Assign_AssetCare_Technician'));
        Assert.areEqual(repair, FeatureManagement.checkPermission('Manage_AssetCare_Repair'));
        Assert.areEqual(consumption, FeatureManagement.checkPermission('Consume_AssetCare_Spare_Parts'));
        Assert.isFalse(Product2.Stock_Quantity__c.getDescribe().isUpdateable());
        Assert.isFalse(Case.Total_Parts_Cost__c.getDescribe().isUpdateable());
        Assert.isFalse(Spare_Part_Usage__c.SObjectType.getDescribe().isDeletable());
    }

    @IsTest
    static void salesCanDeliverButCannotAccessService() {
        User sales = operator('Sales_Operator');
        AssetDeliveryServiceTest.createSales();
        Id sale = [SELECT Id FROM Opportunity WHERE Name='Main'].Id;
        System.runAs(sales) {
            checkActions(true, false, false, false, false);
            Assert.isFalse(Case.SObjectType.getDescribe().isAccessible());
            Assert.isFalse(Opportunity.Delivery_Status__c.getDescribe().isUpdateable());
            Assert.isTrue(Lead.SObjectType.getDescribe().isCreateable());
            AssetDeliveryPreview preview = AssetDeliveryService.preview(sale);
            Assert.areEqual(3, preview.unitCount);
            AssetDeliveryRequest request = new AssetDeliveryRequest();
            request.opportunityId = sale;
            request.deliveryDate = Date.today();
            request.lines = new List<AssetDeliveryLine>();
            for (OpportunityLineItem sold : preview.lines) {
                AssetDeliveryLine line = new AssetDeliveryLine();
                line.lineId = sold.Id;
                line.serialNumbers = sold.Quantity == 2 ? new List<String>{'SA-1','SA-2'} : new List<String>{'SA-3'};
                request.lines.add(line);
            }
            Assert.areEqual(3, AssetDeliveryService.confirm(request).assetIds.size());
            try {
                SparePartConsumptionService.preview(null);
                Assert.fail('Sales cannot post inventory.');
            } catch (SparePartConsumptionService.ConsumptionException ex) {
                Assert.isTrue(ex.getMessage().contains('Consumption access'));
            }
        }
    }

    @IsTest
    static void coordinatorNeedsSharedTechniciansAndCanAuthorize() {
        User coordinator = operator('Service_Coordinator');
        TechnicianAssignmentServiceTest.createFixtures();
        Id ticket = [SELECT Id FROM Case WHERE Subject='New'].Id;
        Id technician = [SELECT Id FROM Technician__c WHERE Technician_Code__c='A'].Id;
        System.runAs(coordinator) {
            checkActions(false, true, true, false, false);
            Assert.isTrue(Case.SObjectType.getDescribe().isCreateable());
            Assert.isFalse(Case.Repair_Notes__c.getDescribe().isUpdateable());
            Assert.isFalse(Technician__c.SObjectType.getDescribe().isUpdateable());
            update as user new Case(Id=ticket, Customer_Approval_Status__c='Not Required', Status='Ready for Assignment');
            Assert.areEqual(0, TechnicianAssignmentService.eligible(ticket).size());
        }
        insert new Technician__Share(ParentId=technician, UserOrGroupId=coordinator.Id, AccessLevel='Read');
        System.runAs(coordinator) {
            Assert.areEqual(technician, TechnicianAssignmentService.recommend(ticket).technicianId);
            Assert.areEqual(technician, TechnicianAssignmentService.confirm(ticket, technician).technicianId);
            Assert.isFalse(Database.update(new Case(Id=ticket, Status='In Repair'), false, AccessLevel.USER_MODE).isSuccess());
        }
    }

    @IsTest
    static void repairCanProgressButCannotAuthorizeOrAssign() {
        User repair = operator('Repair_Operator');
        TechnicianAssignmentServiceTest.createFixtures();
        Id ticket = [SELECT Id FROM Case WHERE Subject='Covered'].Id;
        Id technician = [SELECT Id FROM Technician__c WHERE Technician_Code__c='A'].Id;
        System.runAs(TechnicianAssignmentServiceTest.operator(true)) {
            TechnicianAssignmentService.confirm(ticket, technician);
        }
        System.runAs(repair) {
            checkActions(false, false, false, true, false);
            Assert.isFalse(Case.Customer_Approval_Status__c.getDescribe().isUpdateable());
            Assert.isFalse(Case.SObjectType.getDescribe().isCreateable());
            update as user new Case(Id=ticket, Status='In Repair');
            update as user new Case(Id=ticket, Status='Closed', Repair_Notes__c='Replaced and tested the motor.');
            Assert.areEqual('Closed', [SELECT Status FROM Case WHERE Id=:ticket WITH USER_MODE].Status);
            try {
                TechnicianAssignmentService.preview(ticket);
                Assert.fail('Repair cannot assign technicians.');
            } catch (TechnicianAssignmentService.AssignmentException ex) {
                Assert.isTrue(ex.getMessage().contains('Technician Assignment access'));
            }
        }
    }

    @IsTest
    static void inventoryPostsUsageWithoutDirectStockOrRepairEdits() {
        User inventory = operator('Inventory_Operator');
        SparePartConsumptionServiceTest.createFixtures();
        Id ticket = [SELECT Id FROM Case WHERE Subject='Covered'].Id;
        Id product = [SELECT Id FROM Product2 WHERE ProductCode='FILTER'].Id;
        System.runAs(inventory) {
            checkActions(false, false, false, false, true);
            Assert.isFalse(Case.Repair_Notes__c.getDescribe().isUpdateable());
            Assert.isFalse(Spare_Part_Usage__c.SObjectType.getDescribe().isUpdateable());
            Assert.isFalse(Product2.SObjectType.getDescribe().isUpdateable());
            Assert.isTrue(Case.Assigned_Technician__c.getDescribe().isAccessible());
            Assert.areEqual(2, SparePartConsumptionService.preview(ticket).size());
            SparePartLine line = new SparePartLine();
            line.productId = product;
            line.quantity = 2;
            Assert.areEqual(1, SparePartConsumptionService.consume(ticket, 'ROLE-1', new List<SparePartLine>{line}).size());
            Assert.areEqual(14.50, [SELECT Total_Parts_Cost__c FROM Case WHERE Id=:ticket WITH USER_MODE].Total_Parts_Cost__c);
            Assert.areEqual(8, [SELECT Stock_Quantity__c FROM Product2 WHERE Id=:product WITH USER_MODE].Stock_Quantity__c);
            Assert.isFalse(Database.update(new Case(Id=ticket, Status='Closed'), false, AccessLevel.USER_MODE).isSuccess());
        }
    }
}
