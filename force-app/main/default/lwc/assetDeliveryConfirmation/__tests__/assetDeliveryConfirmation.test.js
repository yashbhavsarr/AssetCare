import { createElement } from 'lwc';
import Delivery from 'c/assetDeliveryConfirmation';
import preview from '@salesforce/apex/AssetDeliveryController.preview';
import confirm from '@salesforce/apex/AssetDeliveryController.confirm';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';

jest.mock('@salesforce/apex/AssetDeliveryController.preview', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/AssetDeliveryController.confirm', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('lightning/actions', () => ({
    CloseActionScreenEvent: class extends Event { constructor() { super('close'); } }
}), { virtual: true });
jest.mock('lightning/refresh', () => ({
    RefreshEvent: class extends Event { constructor() { super('refresh'); } }
}), { virtual: true });

const sale = {
    opportunityName: 'Equipment sale', customerName: 'ABC', stage: 'Closed Won',
    deliveryStatus: 'Pending', today: '2026-01-31', unitCount: 3,
    lines: [
        { Id: 'one', Quantity: 2, Product2: { Name: 'Pump', ProductCode: 'P1', Warranty_Months__c: 12 } },
        { Id: 'two', Quantity: 1, Product2: { Name: 'Motor', ProductCode: 'M1', Warranty_Months__c: 24 } }
    ]
};
const flush = () => new Promise(resolve => setTimeout(resolve, 0));
function mount() {
    const element = createElement('c-asset-delivery-confirmation', { is: Delivery });
    document.body.appendChild(element);
    return element;
}
function enter(input, value) {
    input.value = value;
    input.dispatchEvent(new CustomEvent('change'));
}
async function form() {
    preview.mockResolvedValue(sale);
    const element = mount();
    element.recordId = 'sale';
    await flush();
    const root = element.shadowRoot;
    const inputs = Array.from(root.querySelectorAll('[data-unit]'));
    const date = root.querySelector('[data-date]');
    for (const input of [...inputs, date]) {
        let error;
        jest.spyOn(input, 'setCustomValidity').mockImplementation(message => { error = message; });
        jest.spyOn(input, 'reportValidity').mockImplementation(() => !error);
    }
    return { element, root, inputs, date, submit: root.querySelector('[data-confirm]') };
}
afterEach(() => {
    while (document.body.firstChild) document.body.removeChild(document.body.firstChild);
    jest.restoreAllMocks();
    jest.clearAllMocks();
});

it('waits for recordId, displays the summary and defaults to the server date', async () => {
    const element = mount();
    expect(preview).not.toHaveBeenCalled();
    expect(element.shadowRoot.querySelector('lightning-spinner')).toBeTruthy();
    preview.mockResolvedValue(sale);
    element.recordId = 'sale';
    await flush();
    expect(preview).toHaveBeenCalledWith({ opportunityId: 'sale' });
    expect(element.shadowRoot.querySelector('[data-date]').value).toBe(sale.today);
    expect(element.shadowRoot.querySelectorAll('fieldset')).toHaveLength(2);
    expect(element.shadowRoot.querySelectorAll('[data-unit]')).toHaveLength(3);
    expect(element.shadowRoot.textContent).toContain('Pump · P1');
});
it.each(['Already delivered', 'Closed Won required', 'No equipment'])('blocks submission for %s', async blocker => {
    preview.mockResolvedValue({ ...sale, blocker });
    const element = mount();
    element.recordId = 'sale';
    await flush();
    expect(element.shadowRoot.textContent).toContain(blocker);
    expect(element.shadowRoot.querySelector('[data-unit]')).toBeNull();
});
it('shows authorization failures and allows cancel', async () => {
    preview.mockRejectedValue({ body: { message: 'Permission required' } });
    const element = mount();
    const close = jest.fn();
    element.addEventListener('close', close);
    element.recordId = 'sale';
    await flush();
    expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('Permission required');
    element.shadowRoot.querySelector('lightning-button').click();
    expect(close).toHaveBeenCalledTimes(1);
});
it('rejects blank and normalized duplicate serials across lines', async () => {
    const { inputs, submit, root } = await form();
    enter(inputs[0], 'a1');
    enter(inputs[1], ' ');
    enter(inputs[2], ' A1 ');
    await flush();
    expect(root.textContent).toContain('2 of 3');
    submit.click();
    expect(inputs[1].setCustomValidity).toHaveBeenCalledWith('Enter a serial number.');
    expect(inputs[2].setCustomValidity).toHaveBeenCalledWith('This serial number appears more than once.');
    expect(confirm).not.toHaveBeenCalled();
});
it('keeps entered values on server rejection and allows correction', async () => {
    const { inputs, date, submit, root } = await form();
    inputs.forEach((input, i) => enter(input, 'S' + i));
    enter(date, '2026-01-30');
    confirm.mockRejectedValue({ body: { message: 'Serial already registered' } });
    await flush();
    submit.click();
    await flush();
    expect(root.querySelector('[role="alert"]').textContent).toContain('Serial already registered');
    expect(inputs[0].value).toBe('S0');
    expect(date.value).toBe('2026-01-30');
    expect(submit.disabled).toBe(false);
});
it('submits once, refreshes and closes after success', async () => {
    const { inputs, submit, element } = await form();
    const close = jest.fn();
    const refresh = jest.fn();
    const toast = jest.fn();
    element.addEventListener('close', close);
    element.addEventListener('refresh', refresh);
    element.addEventListener('lightning__showtoast', toast);
    inputs.forEach((input, i) => enter(input, ' S' + i));
    let finish;
    confirm.mockImplementation(() => new Promise(resolve => { finish = resolve; }));
    await flush();
    submit.click();
    submit.click();
    await flush();
    expect(submit.disabled).toBe(true);
    expect(confirm).toHaveBeenCalledTimes(1);
    expect(confirm).toHaveBeenCalledWith({ request: {
        opportunityId: 'sale', deliveryDate: sale.today,
        lines: [{ lineId: 'one', serialNumbers: ['S0', 'S1'] }, { lineId: 'two', serialNumbers: ['S2'] }]
    } });
    finish({ assetIds: ['a', 'b', 'c'] });
    await flush();
    expect(notifyRecordUpdateAvailable).toHaveBeenCalledWith([{ recordId: 'sale' }]);
    expect(refresh).toHaveBeenCalledTimes(1);
    expect(toast).toHaveBeenCalledTimes(1);
    expect(close).toHaveBeenCalledTimes(1);
})
