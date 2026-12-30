import { LightningElement, api } from 'lwc';
import { CloseActionScreenEvent } from 'lightning/actions';
import { ShowToastEvent } from 'lightning/platformShowToastEvent';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';
import { RefreshEvent } from 'lightning/refresh';
import preview from '@salesforce/apex/AssetDeliveryController.preview';
import confirm from '@salesforce/apex/AssetDeliveryController.confirm';

export default class AssetDeliveryConfirmation extends LightningElement {
    opportunityId;
    sale;
    groups = [];
    deliveryDate;
    error;
    loading = true;
    saving = false;

    @api
    get recordId() {
        return this.opportunityId;
    }

    set recordId(value) {
        if (!value || value === this.opportunityId) {
            return;
        }
        this.opportunityId = value;
        this.loadPreview(value);
    }

    async loadPreview(opportunityId) {
        this.loading = true;
        this.error = undefined;
        this.sale = undefined;
        this.groups = [];
        try {
            const sale = await preview({ opportunityId });
            if (opportunityId !== this.opportunityId) {
                return;
            }
            this.sale = sale;
            this.deliveryDate = sale.today;
            if (!sale.blocker) {
                this.groups = sale.lines.map(line => ({
                    id: line.Id,
                    name: line.Product2.Name,
                    code: line.Product2.ProductCode,
                    quantity: line.Quantity,
                    months: line.Product2.Warranty_Months__c,
                    units: Array.from({ length: line.Quantity }, (_, index) => ({
                        key: `${line.Id}-${index}`,
                        label: `${line.Product2.Name} serial number ${index + 1}`,
                        value: ''
                    }))
                }));
            }
        } catch (error) {
            if (opportunityId === this.opportunityId) {
                this.error = error.body?.message || 'Unable to load delivery details. Check your access and try again.';
            }
        } finally {
            if (opportunityId === this.opportunityId) {
                this.loading = false;
            }
        }
    }

    get canConfirm() {
        return this.sale && !this.sale.blocker && this.groups.length > 0;
    }

    get completed() {
        return this.groups.flatMap(group => group.units).filter(unit => unit.value.trim()).length;
    }

    handleDate(event) {
        this.deliveryDate = event.target.value;
        this.error = undefined;
    }

    handleSerial(event) {
        const { value, dataset } = event.target;
        this.groups = this.groups.map(group => ({
            ...group,
            units: group.units.map(unit => unit.key === dataset.unit ? { ...unit, value } : unit)
        }));
        this.error = undefined;
        for (const input of this.template.querySelectorAll('[data-unit]')) {
            input.setCustomValidity('');
        }
    }

    validateInputs() {
        const inputs = Array.from(this.template.querySelectorAll('[data-unit]'));
        const counts = new Map();
        for (const input of inputs) {
            const key = input.value.trim().toUpperCase();
            counts.set(key, (counts.get(key) || 0) + 1);
        }
        let valid = this.template.querySelector('[data-date]').reportValidity();
        for (const input of inputs) {
            const key = input.value.trim().toUpperCase();
            let message = '';
            if (!key) {
                message = 'Enter a serial number.';
            } else if (counts.get(key) > 1) {
                message = 'This serial number appears more than once.';
            }
            input.setCustomValidity(message);
            valid = input.reportValidity() && valid;
        }
        return valid;
    }

    async handleConfirm() {
        if (this.saving || !this.canConfirm || !this.validateInputs()) {
            return;
        }
        this.saving = true;
        this.error = undefined;
        const request = {
            opportunityId: this.opportunityId,
            deliveryDate: this.deliveryDate,
            lines: this.groups.map(group => ({
                lineId: group.id,
                serialNumbers: group.units.map(unit => unit.value.trim())
            }))
        };
        let result;
        try {
            result = await confirm({ request });
        } catch (error) {
            this.error = error.body?.message || 'Unable to confirm delivery. Check the opportunity before retrying.';
            this.saving = false;
            return;
        }
        try {
            await notifyRecordUpdateAvailable([{ recordId: request.opportunityId }]);
            this.dispatchEvent(new RefreshEvent());
            this.dispatchEvent(new ShowToastEvent({
                title: 'Delivery confirmed',
                message: `Registered ${result.assetIds.length} assets.`,
                variant: 'success'
            }));
        } catch {
            this.dispatchEvent(new ShowToastEvent({
                title: 'Delivery confirmed',
                message: 'Refresh the opportunity to see the updated delivery details.',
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
