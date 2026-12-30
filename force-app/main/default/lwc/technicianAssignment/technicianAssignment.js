import { LightningElement, api } from 'lwc';
import { CloseActionScreenEvent } from 'lightning/actions';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import { RefreshEvent } from 'lightning/refresh';
import preview from '@salesforce/apex/TechnicianAssignmentController.preview';
import confirm from '@salesforce/apex/TechnicianAssignmentController.confirm';

export default class TechnicianAssignment extends LightningElement {
    caseId;
    details;
    selectedId;
    error;
    loading = true;
    saving = false;

    @api
    get recordId() {
        return this.caseId;
    }

    set recordId(value) {
        if (value && value !== this.caseId) {
            this.caseId = value;
            this.loadPreview(value);
        }
    }

    async loadPreview(caseId, message) {
        this.loading = true;
        this.details = undefined;
        this.selectedId = undefined;
        this.error = message;
        try {
            const details = await preview({ caseId });
            if (caseId === this.caseId) {
                this.details = details;
                this.selectedId = details.recommendedId;
            }
        } catch (error) {
            if (caseId === this.caseId) {
                this.error = error.body?.message || 'Unable to load technicians. Check your access and reopen the action.';
            }
        } finally {
            if (caseId === this.caseId) {
                this.loading = false;
            }
        }
    }

    get rows() {
        return this.details.candidates.map(candidate => ({
            ...candidate,
            selected: candidate.technicianId === this.selectedId,
            recommended: candidate.technicianId === this.details.recommendedId,
            utilization: Math.round(100 * candidate.workload / candidate.capacity)
        }));
    }

    get hasCandidates() {
        return this.details?.candidates.length > 0;
    }

    get disabled() {
        return this.saving || !this.selectedId;
    }

    select(event) {
        this.selectedId = event.target.value;
        this.error = undefined;
    }

    async handleConfirm() {
        if (this.disabled || this.loading) {
            return;
        }
        const caseId = this.caseId;
        this.saving = true;
        this.error = undefined;
        try {
            await confirm({ caseId, technicianId: this.selectedId });
        } catch (error) {
            const message = error.body?.message || 'Unable to confirm assignment. Review the latest case details.';
            await this.loadPreview(caseId, message);
            this.saving = false;
            return;
        }
        try {
            await notifyRecordUpdateAvailable([{ recordId: caseId }]);
            this.dispatchEvent(new RefreshEvent());
            this.dispatchEvent(new ShowToastEvent({
                title: 'Technician assigned',
                message: 'The case is now Assigned.',
                variant: 'success'
            }));
        } catch {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Technician assigned',
                message: 'Refresh the case to see the assignment.',
                variant: 'warning'
            }));
        } finally {
            this.close();
        }
    }

    close() {
        this.dispatchEvent(new CloseActionScreenEvent());
    }
}
