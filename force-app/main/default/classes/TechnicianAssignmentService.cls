public with sharing class TechnicianAssignmentService {
    public class AssignmentException extends Exception {}
    private static Case pendingAssignment;

    public static TechnicianAssignmentPreview preview(Id caseId) {
        Case ticket = readCase(caseId, false);
        TechnicianAssignmentPreview details = new TechnicianAssignmentPreview();
        details.caseNumber = ticket.CaseNumber;
        details.subject = ticket.Subject;
        details.status = ticket.Status;
        details.warrantyEligibility = ticket.Warranty_Eligibility__c;
        details.specialization = ticket.Asset?.Product2?.Family;
        details.blocker = blockerFor(ticket);
        details.candidates = new List<TechnicianCandidate>();
        if (details.blocker == null) {
            details.candidates = candidatesFor(details.specialization);
            details.recommendedId = bestCandidate(details.candidates)?.technicianId;
        }
        return details;
    }

    public static List<TechnicianCandidate> eligible(Id caseId) {
        return candidatesFor(loadCase(caseId, false).Asset.Product2.Family);
    }

    private static List<TechnicianCandidate> candidatesFor(String family) {
        try {
            List<Technician__c> technicians = [
                SELECT Id, Name, Technician_Code__c, Specialization__c, Max_Concurrent_Cases__c
                FROM Technician__c
                WHERE Active__c = true AND Available__c = true AND Specialization__c = :family
                WITH USER_MODE ORDER BY Technician_Code__c, Id
            ];
            return availableCapacity(technicians);
        } catch (QueryException ex) {
            throw new AssignmentException('Check technician access and retry.');
        }
    }

    public static TechnicianCandidate recommend(Id caseId) {
        return bestCandidate(eligible(caseId));
    }

    private static TechnicianCandidate bestCandidate(List<TechnicianCandidate> candidates) {
        TechnicianCandidate best;
        // Preserve code order on equal ratios and avoid rounding near ties.
        for (TechnicianCandidate candidate : candidates) {
            if (best == null || candidate.workload * best.capacity < best.workload * candidate.capacity) {
                best = candidate;
            }
        }
        return best;
    }

    public static TechnicianAssignmentResult confirm(Id caseId, Id technicianId) {
        Case ticket = loadCase(caseId, true);
        if (technicianId == null || technicianId.getSObjectType() != Technician__c.SObjectType) {
            throw new AssignmentException('Select a technician.');
        }
        if (pendingAssignment != null) {
            throw new AssignmentException('An assignment is already in progress.');
        }
        try {
            List<Technician__c> selected = [
                SELECT Id, Name, Technician_Code__c, Specialization__c, Active__c, Available__c, Max_Concurrent_Cases__c
                FROM Technician__c WHERE Id = :technicianId WITH USER_MODE FOR UPDATE
            ];
            if (selected.isEmpty() || !selected[0].Active__c || !selected[0].Available__c ||
                selected[0].Specialization__c != ticket.Asset.Product2.Family) {
                throw new AssignmentException('Select an active, available technician matching the equipment family.');
            }
            if (availableCapacity(selected).isEmpty()) {
                throw new AssignmentException('This technician is at capacity. Select another technician.');
            }
            return saveAssignment(ticket.Id, technicianId);
        } catch (QueryException ex) {
            throw new AssignmentException('Check technician access or retry when the record is available.');
        }
    }

    private static Case loadCase(Id caseId, Boolean lockCase) {
        Case ticket = readCase(caseId, lockCase);
        String blocker = blockerFor(ticket);
        if (blocker != null) {
            throw new AssignmentException(blocker);
        }
        return ticket;
    }

    private static Case readCase(Id caseId, Boolean lockCase) {
        if (!FeatureManagement.checkPermission('Assign_AssetCare_Technician')) {
            throw new AssignmentException('Ask an administrator for AssetCare Technician Assignment access.');
        }
        if (!Case.SObjectType.getDescribe().isUpdateable() || !Case.Status.getDescribe().isUpdateable()) {
            throw new AssignmentException('Case and status edit access are required.');
        }
        if (caseId == null || caseId.getSObjectType() != Case.SObjectType) {
            throw new AssignmentException('Select a service case.');
        }
        List<Case> tickets;
        try {
            String query = 'SELECT Id, CaseNumber, Subject, Status, RecordType.DeveloperName, Asset.Product2.Family, ' +
                'Assigned_Technician__c, Assigned_At__c, Warranty_Eligibility__c, Customer_Approval_Status__c, ' +
                'Repair_Estimate__c, Customer_Approval_Date__c, Approval_Method__c, Approval_Notes__c ' +
                'FROM Case WHERE Id = :caseId';
            if (lockCase) {
                query += ' FOR UPDATE';
            }
            tickets = Database.queryWithBinds(query, new Map<String, Object>{'caseId' => caseId}, AccessLevel.USER_MODE);
        } catch (QueryException ex) {
            throw new AssignmentException('Check case and equipment access or retry when the case is available.');
        }
        if (tickets.isEmpty()) {
            throw new AssignmentException('The case is missing or unavailable.');
        }
        List<UserRecordAccess> access = [
            SELECT RecordId, HasEditAccess FROM UserRecordAccess
            WHERE UserId = :UserInfo.getUserId() AND RecordId = :caseId
        ];
        if (access.isEmpty() || !access[0].HasEditAccess) {
            throw new AssignmentException('You need edit access to this case.');
        }
        return tickets[0];
    }

    private static String blockerFor(Case ticket) {
        if (ticket.Assigned_Technician__c != null || ticket.Assigned_At__c != null) {
            return 'This case already has an assignment. Reassignment is unavailable.';
        }
        if (ticket.RecordType == null || ticket.RecordType.DeveloperName != 'Equipment_Service' ||
            ticket.Status != 'Ready for Assignment') {
            return 'Select an Equipment Service case that is Ready for Assignment.';
        }
        if (!authorizedRepair(ticket)) {
            return 'Complete repair authorization before assigning a technician.';
        }
        if (ticket.Asset == null || ticket.Asset.Product2 == null || String.isBlank(ticket.Asset.Product2.Family)) {
            return 'Set the equipment product family before assignment.';
        }
        return null;
    }

    @TestVisible
    private static Boolean authorizedRepair(Case ticket) {
        return (ticket.Warranty_Eligibility__c == 'Covered' && ticket.Customer_Approval_Status__c == 'Not Required') ||
            (ticket.Warranty_Eligibility__c == 'Not Covered' && ticket.Customer_Approval_Status__c == 'Approved' &&
            ticket.Repair_Estimate__c > 0 && ticket.Customer_Approval_Date__c != null &&
            ticket.Customer_Approval_Date__c <= Date.today() && !String.isBlank(ticket.Approval_Method__c) &&
            !String.isBlank(ticket.Approval_Notes__c));
    }

    private static List<TechnicianCandidate> availableCapacity(List<Technician__c> technicians) {
        List<TechnicianCandidate> candidates = new List<TechnicianCandidate>();
        if (technicians.isEmpty()) {
            return candidates;
        }
        Map<Id, Integer> counts = new Workload().countsFor(new Map<Id, Technician__c>(technicians).keySet());
        for (Technician__c technician : technicians) {
            Integer count = counts.containsKey(technician.Id) ? counts.get(technician.Id) : 0;
            if (technician.Max_Concurrent_Cases__c > count) {
                TechnicianCandidate candidate = new TechnicianCandidate();
                candidate.technicianId = technician.Id;
                candidate.name = technician.Name;
                candidate.code = technician.Technician_Code__c;
                candidate.specialization = technician.Specialization__c;
                candidate.workload = count;
                candidate.capacity = technician.Max_Concurrent_Cases__c.intValue();
                candidates.add(candidate);
            }
        }
        return candidates;
    }

    // Only aggregate counts for already visible technicians cross the sharing boundary.
    private without sharing class Workload {
        public Map<Id, Integer> countsFor(Set<Id> technicianIds) {
            Map<Id, Integer> counts = new Map<Id, Integer>();
            for (AggregateResult row : [
                SELECT Assigned_Technician__c technician, COUNT(Id) total
                FROM Case WHERE Assigned_Technician__c IN :technicianIds AND IsClosed = false
                GROUP BY Assigned_Technician__c
            ]) {
                counts.put((Id)row.get('technician'), (Integer)row.get('total'));
            }
            return counts;
        }
    }

    private static TechnicianAssignmentResult saveAssignment(Id caseId, Id technicianId) {
        // Match the second precision of the stored Case field and trigger context.
        Datetime assignedAt = Datetime.newInstance((System.now().getTime() / 1000) * 1000);
        pendingAssignment = new Case(Id=caseId, Assigned_Technician__c=technicianId,
            Assigned_At__c=assignedAt, Status='Assigned');
        try {
            // Status access and record edit rights were verified. Only the two managed fields need elevated writes.
            update as system pendingAssignment;
        } catch (DmlException ex) {
            throw new AssignmentException('Assignment failed. Refresh the case and check authorization before retrying.');
        } finally {
            pendingAssignment = null;
        }
        TechnicianAssignmentResult result = new TechnicianAssignmentResult();
        result.caseId = caseId;
        result.technicianId = technicianId;
        result.assignedAt = assignedAt;
        return result;
    }

    public static void guardAssignments(List<Case> tickets, Map<Id, Case> previous) {
        Id serviceType = Case.SObjectType.getDescribe().getRecordTypeInfosByDeveloperName()
            .get('Equipment_Service').getRecordTypeId();
        for (Case ticket : tickets) {
            Case oldTicket = previous == null ? null : previous.get(ticket.Id);
            Boolean changed = oldTicket == null
                ? ticket.Assigned_Technician__c != null || ticket.Assigned_At__c != null
                : ticket.Assigned_Technician__c != oldTicket.Assigned_Technician__c ||
                    ticket.Assigned_At__c != oldTicket.Assigned_At__c;
            if (changed) {
                if (pendingAssignment != null && oldTicket != null && oldTicket.Status == 'Ready for Assignment' &&
                    ticket.Id == pendingAssignment.Id && ticket.Status == 'Assigned' &&
                    ticket.Assigned_Technician__c == pendingAssignment.Assigned_Technician__c &&
                    ticket.Assigned_At__c == pendingAssignment.Assigned_At__c) {
                    pendingAssignment = null;
                } else {
                    ticket.addError('Use technician assignment. Reassignment and unassignment are unavailable.');
                }
            } else if (ticket.RecordTypeId == serviceType &&
                (ticket.Status == 'Assigned' || ticket.Status == 'In Repair') &&
                (ticket.Assigned_Technician__c == null || ticket.Assigned_At__c == null)) {
                ticket.addError('Assign a technician before starting repairs.');
            }
        }
    }
}
