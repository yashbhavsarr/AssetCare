import { LightningElement, api, wire } from 'lwc';
import { getRecord, getFieldValue, notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import { CloseActionScreenEvent } from 'lightning/actions';
import { RefreshEvent } from 'lightning/refresh';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import CASE_NUMBER from '@salesforce/schema/Case.CaseNumber';
import SUBJECT from '@salesforce/schema/Case.Subject';
import STATUS from '@salesforce/schema/Case.Status';
import USER_ID from '@salesforce/user/Id';
import preview from '@salesforce/apex/SparePartConsumptionController.preview';
import consume from '@salesforce/apex/SparePartConsumptionController.consume';

const fields = [CASE_NUMBER, SUBJECT, STATUS];
const currency = new Intl.NumberFormat('en-US', { style: 'currency', currency: 'USD' });

export default class SparePartConsumption extends LightningElement {
    caseId;
    parts = [];
    quantities = {};
    search = '';
    loading = true;
    saving = false;
    error;
    pending;

    @api
    get recordId() {
        return this.caseId;
    }

    set recordId(value) {
        if (value && value !== this.caseId) {
            this.caseId = value;
            this.quantities = {};
            this.search = '';
            this.pending = this.savedRequest();
            this.load(value, this.pending && 'A previous request may have posted. Check usage or retry the same request.');
        }
    }

    get storageKey() {
        return 'assetcare:usage:' + USER_ID + ':' + this.caseId;
    }

    savedRequest() {
        try {
            const request = JSON.parse(sessionStorage.getItem(this.storageKey));
            return request?.caseId === this.caseId ? request : undefined;
        } catch {
            return undefined;
        }
    }

    rememberRequest() {
        try {
            if (this.pending) {
                sessionStorage.setItem(this.storageKey, JSON.stringify(this.pending));
            } else {
                sessionStorage.removeItem(this.storageKey);
            }
        } catch {
            // The open action retains the request if browser storage is unavailable.
        }
    }

    @wire(getRecord, { recordId: '$caseId', fields }) ticket;

    get caseNumber() {
        return getFieldValue(this.ticket.data, CASE_NUMBER);
    }

    get subject() {
        return getFieldValue(this.ticket.data, SUBJECT);
    }

    get status() {
        return getFieldValue(this.ticket.data, STATUS);
    }

    async load(caseId, message) {
        this.loading = true;
        this.parts = [];
        this.error = message;
        try {
            const parts = await preview({ caseId });
            if (caseId === this.caseId) {
                this.parts = parts;
                this.quantities = Object.fromEntries(parts.map(part => [
                    part.productId, this.quantities[part.productId] || ''
                ]));
                for (const line of this.pending?.lines || []) {
                    this.quantities[line.productId] = String(line.quantity);
                }
            }
        } catch (error) {
            if (caseId === this.caseId) {
                this.error = error.body?.message || 'Unable to load parts. Check your access and reopen the action.';
            }
        } finally {
            if (caseId === this.caseId) {
                this.loading = false;
            }
        }
    }

    get rows() {
        return this.parts.map(part => {
            const value = this.quantities[part.productId];
            const quantity = Number(value);
            const invalid = value !== '' && (!Number.isInteger(quantity) || quantity < 1 || quantity > part.stock);
            return {
                ...part, value, quantity, invalid,
                price: currency.format(part.unitPrice),
                cents: Math.round(part.unitPrice * 100) * quantity,
                message: quantity > part.stock ? 'Quantity exceeds available stock.' : 'Enter a positive whole number.'
            };
        });
    }

    get visibleParts() {
        const query = this.search.trim().toLowerCase();
        return this.rows.filter(part => [part.name, part.code].some(text => text?.toLowerCase().includes(query)));
    }

    get noMatches() {
        return !this.visibleParts.length;
    }

    get empty() {
        return !this.loading && !this.error && !this.parts.length;
    }

    get selected() {
        return this.rows.filter(part => part.value !== '');
    }

    get total() {
        return currency.format(this.selected.reduce((sum, part) => sum + part.cents, 0) / 100);
    }

    get invalid() {
        return this.selected.some(part => part.invalid);
    }

    get locked() {
        return this.saving || !!this.pending;
    }

    get disabled() {
        return this.loading || this.saving || !this.ticket.data ||
            (!this.pending && (!this.selected.length || this.invalid));
    }

    get buttonLabel() {
        return this.pending ? 'Retry Same Request' : 'Confirm Usage';
    }

    filter(event) {
        this.search = event.target.value;
    }

    changeQuantity(event) {
        if (this.locked) return;
        const { value, dataset } = event.target;
        this.quantities = { ...this.quantities, [dataset.product]: value };
        this.error = undefined;
    }

    async submit() {
        if (this.disabled) return;
        this.saving = true;
        this.error = undefined;
        const caseId = this.caseId;
        const retry = !!this.pending;
        try {
            if (!this.pending) {
                const bytes = crypto.getRandomValues(new Uint8Array(16));
                this.pending = {
                    caseId,
                    requestId: Array.from(bytes, byte => byte.toString(16).padStart(2, '0')).join(''),
                    lines: this.selected.map(({ productId, quantity }) => ({ productId, quantity }))
                };
            }
            this.rememberRequest();
            const result = await consume(this.pending);
            if (result.rejection) {
                this.pending = undefined;
                this.rememberRequest();
                if (retry) {
                    this.quantities = {};
                    this.error = result.rejection + ' Check related usage before starting another request.';
                } else {
                    await this.load(caseId, result.rejection);
                }
                this.saving = false;
                return;
            }
            if (!result.usageIds?.length) throw new Error('Missing confirmation');
        } catch {
            this.error = 'The result is uncertain. Retry the same request or check related usage before posting again.';
            this.saving = false;
            return;
        }
        this.pending = undefined;
        this.rememberRequest();
        try {
            await notifyRecordUpdateAvailable([{ recordId: caseId }]);
            this.dispatchEvent(new RefreshEvent());
            this.dispatchEvent(new ShowToastEvent({ title: 'Spare parts recorded', variant: 'success' }));
        } catch {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Spare parts recorded', message: 'Refresh the Case to see usage.', variant: 'warning'
            }));
        } finally {
            this.close();
        }
    }

    close() {
        this.dispatchEvent(new CloseActionScreenEvent());
    }
}
