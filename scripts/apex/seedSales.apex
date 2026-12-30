// Run as System Administrator in AssetCareDev after seedCatalogue.apex.
System.assert(!UserInfo.isMultiCurrencyOrganization() && UserInfo.getDefaultCurrency() == 'USD',
    'The sales demo expects single-currency USD.');
String customer = 'ABC Textiles Pvt. Ltd.';
String sale = 'ABC Textiles - Equipment Purchase';
Map<String, Integer> quantities = new Map<String, Integer>{'AC-100'=>2, 'IP-200'=>1};
Set<String> codes = quantities.keySet();
Pricebook2 book = [SELECT Id FROM Pricebook2 WHERE IsStandard = true AND IsActive = true WITH USER_MODE FOR UPDATE];
Map<String, PricebookEntry> prices = new Map<String, PricebookEntry>();
for (PricebookEntry entry : [
    SELECT Id, UnitPrice, Product2.ProductCode FROM PricebookEntry
    WHERE Pricebook2Id = :book.Id AND IsActive = true AND Product2.IsActive = true
    AND Product2.Item_Type__c = 'Equipment' AND Product2.ProductCode IN :codes WITH USER_MODE
]) {
    String code = entry.Product2.ProductCode;
    System.assert(!prices.containsKey(code), 'Duplicate standard price for ' + code);
    prices.put(code, entry);
}
System.assertEquals(codes, prices.keySet(), 'Run seedCatalogue.apex first.');

List<Account> accounts = [SELECT Id, Industry, BillingCity, BillingCountry FROM Account WHERE Name = :customer WITH USER_MODE];
List<Lead> leads = [
    SELECT Id, IsConverted, ConvertedAccountId, ConvertedContactId, ConvertedOpportunityId
    FROM Lead WHERE Company = :customer AND FirstName = 'Riya' AND LastName = 'Mehta' WITH USER_MODE
];
List<Opportunity> sales = [
    SELECT Id, AccountId, IsClosed, Pricebook2Id FROM Opportunity WHERE Name = :sale WITH USER_MODE
];
System.assert(accounts.size() <= 1 && leads.size() <= 1 && sales.size() <= 1, 'Ambiguous demo records.');
if (leads.isEmpty()) {
    System.assert(accounts.isEmpty() && sales.isEmpty(), 'Customer or sale already exists outside this demo.');
    Lead prospect = new Lead(FirstName='Riya', LastName='Mehta', Title='Procurement Representative',
        Company=customer, Industry='Manufacturing', City='Ahmedabad', Country='India', Status='Working - Contacted');
    insert as user prospect;
    leads.add(prospect);
}
Lead prospect = leads[0];
if (!prospect.IsConverted) {
    System.assert(accounts.isEmpty() && sales.isEmpty(), 'Resolve existing customer or sale before conversion.');
    Database.LeadConvert conversion = new Database.LeadConvert();
    conversion.setLeadId(prospect.Id);
    conversion.setConvertedStatus('Closed - Converted');
    conversion.setOpportunityName(sale);
    conversion.setSendNotificationEmail(false);
    Database.LeadConvertResult result = Database.convertLead(conversion);
    System.assert(result.isSuccess(), 'Lead conversion failed.');
    prospect = [SELECT ConvertedAccountId, ConvertedContactId, ConvertedOpportunityId FROM Lead WHERE Id = :prospect.Id WITH USER_MODE];
    accounts = [SELECT Id, Industry, BillingCity, BillingCountry FROM Account WHERE Id = :prospect.ConvertedAccountId WITH USER_MODE];
    sales = [SELECT Id, AccountId, IsClosed, Pricebook2Id FROM Opportunity WHERE Id = :prospect.ConvertedOpportunityId WITH USER_MODE];
}
Account account = accounts[0];
Opportunity opportunity = sales[0];
System.assertEquals(prospect.ConvertedAccountId, account.Id);
System.assertEquals(prospect.ConvertedOpportunityId, opportunity.Id);
System.assertEquals(account.Id, opportunity.AccountId);
System.assertEquals('Manufacturing', account.Industry);
System.assertEquals('Ahmedabad', account.BillingCity);
System.assertEquals('India', account.BillingCountry);
Contact representative = [SELECT AccountId, Title FROM Contact WHERE Id = :prospect.ConvertedContactId WITH USER_MODE];
System.assertEquals(account.Id, representative.AccountId);
System.assertEquals('Procurement Representative', representative.Title);
System.assert(!opportunity.IsClosed, 'The demo has been closed. Reopen it manually before reseeding.');
if (opportunity.Pricebook2Id == null) {
    update as user new Opportunity(Id=opportunity.Id, Pricebook2Id=book.Id);
} else {
    System.assertEquals(book.Id, opportunity.Pricebook2Id, 'Unexpected price book.');
}
Map<Id, OpportunityLineItem> lines = new Map<Id, OpportunityLineItem>();
for (OpportunityLineItem line : [
    SELECT Id, PricebookEntryId, Quantity, UnitPrice FROM OpportunityLineItem
    WHERE OpportunityId = :opportunity.Id WITH USER_MODE
]) {
    System.assert(!lines.containsKey(line.PricebookEntryId), 'Duplicate demo line.');
    lines.put(line.PricebookEntryId, line);
}
List<OpportunityLineItem> missing = new List<OpportunityLineItem>();
for (String code : codes) {
    PricebookEntry price = prices.get(code);
    OpportunityLineItem line = lines.get(price.Id);
    if (line == null) {
        missing.add(new OpportunityLineItem(OpportunityId=opportunity.Id, PricebookEntryId=price.Id,
            Quantity=quantities.get(code), UnitPrice=price.UnitPrice));
    } else {
        System.assertEquals(quantities.get(code), line.Quantity, 'Unexpected quantity for ' + code);
        System.assertEquals(price.UnitPrice, line.UnitPrice, 'Unexpected price for ' + code);
    }
}
System.assertEquals(2, lines.size() + missing.size(), 'Unexpected products on the demo sale.');
if (!missing.isEmpty()) {
    insert as user missing;
}
