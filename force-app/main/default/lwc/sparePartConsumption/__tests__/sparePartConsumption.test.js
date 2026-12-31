import { createElement } from 'lwc';
import Consumption from 'c/sparePartConsumption';
import preview from '@salesforce/apex/SparePartConsumptionController.preview';
import consume from '@salesforce/apex/SparePartConsumptionController.consume';
import { getRecord, notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';

jest.mock('@salesforce/apex/SparePartConsumptionController.preview', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/SparePartConsumptionController.consume', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('lightning/actions', () => ({
    CloseActionScreenEvent: class extends Event { constructor() { super('close'); } }
}), { virtual: true });
jest.mock('lightning/refresh', () => ({
    RefreshEvent: class extends Event { constructor() { super('refresh'); } }
}), { virtual: true });

const parts = [
    { productId: 'a', code: 'SP-1', name: 'Filter', stock: 4, unitPrice: 7.25 },
    { productId: 'b', code: 'SP-2', name: 'Valve', stock: 3, unitPrice: 2.50 }
];
const flush = () => new Promise(resolve => setTimeout(resolve, 0));
function enter(input, value) {
    input.value = value;
    input.dispatchEvent(new CustomEvent('change'));
}
async function open() {
    const element = createElement('c-spare-part-consumption', { is: Consumption });
    document.body.appendChild(element);
    expect(preview).not.toHaveBeenCalled();
    expect(element.shadowRoot.querySelector('lightning-spinner')).toBeTruthy();
    element.recordId = 'case';
    getRecord.emit({ fields: {
        CaseNumber: { value: '0001' }, Subject: { value: 'Pump fault' }, Status: { value: 'In Repair' }
    } });
    await flush();
    return element;
}
beforeEach(() => preview.mockResolvedValue(parts));
afterEach(() => {
    while (document.body.firstChild) document.body.removeChild(document.body.firstChild);
    sessionStorage.clear();
    jest.clearAllMocks();
});

it('shows the Case and keeps selected parts across searches', async () => {
    const root = (await open()).shadowRoot;
    expect(root.textContent).toContain('0001 · Pump fault');
    expect(root.textContent).toContain('In Repair');
    expect(root.textContent).toContain('4 available · $7.25');
    enter(root.querySelector('[data-product="a"]'), '2');
    enter(root.querySelector('lightning-input'), 'SP-2');
    await flush();
    expect(root.querySelectorAll('[data-product]')).toHaveLength(1);
    enter(root.querySelector('[data-product="b"]'), '3');
    await flush();
    expect(root.textContent).toContain('Total $22.00');
    expect(consume).not.toHaveBeenCalled();
});

it.each(['0', '-1', '1.5', '5'])('blocks invalid quantity %s', async value => {
    const root = (await open()).shadowRoot;
    enter(root.querySelector('[data-product]'), value);
    await flush();
    expect(root.querySelector('[data-confirm]').disabled).toBe(true);
    expect(root.querySelector('[role="alert"]')).toBeTruthy();
    expect(consume).not.toHaveBeenCalled();
});

it.each(['Consumption access required', 'Case must be In Repair'])('displays %s', async message => {
    preview.mockRejectedValueOnce({ body: { message } });
    const root = (await open()).shadowRoot;
    expect(root.querySelector('[role="alert"]').textContent).toContain(message);
    expect(root.querySelector('[data-confirm]').disabled).toBe(true);
});

it('refreshes stock after a definite rejection', async () => {
    const root = (await open()).shadowRoot;
    enter(root.querySelector('[data-product]'), '3');
    await flush();
    consume.mockResolvedValueOnce({ rejection: 'Insufficient stock' });
    preview.mockResolvedValueOnce([{ ...parts[0], stock: 1 }]);
    root.querySelector('[data-confirm]').click();
    await flush();
    expect(root.textContent).toContain('Insufficient stock');
    expect(root.querySelector('[data-confirm]').disabled).toBe(true);
    expect(root.querySelector('[data-product]').value).toBe('3');
});

it('retries the identical request after a lost response and refreshes once', async () => {
    const element = await open();
    const root = element.shadowRoot;
    const close = jest.fn();
    const refresh = jest.fn();
    element.addEventListener('close', close);
    element.addEventListener('refresh', refresh);
    enter(root.querySelector('[data-product="a"]'), '2');
    enter(root.querySelector('[data-product="b"]'), '1');
    await flush();
    consume.mockRejectedValueOnce(new Error('Connection lost')).mockResolvedValueOnce({ usageIds: ['one', 'two'] });
    const submit = root.querySelector('[data-confirm]');
    submit.click();
    submit.click();
    await flush();
    expect(consume).toHaveBeenCalledTimes(1);
    expect(root.querySelector('[data-product]').disabled).toBe(true);
    expect(submit.label).toBe('Retry Same Request');
    expect(close).not.toHaveBeenCalled();
    submit.click();
    await flush();
    expect(consume.mock.calls[0][0].requestId).toMatch(/^[a-f0-9]{32}$/);
    expect(consume.mock.calls[1][0]).toEqual(consume.mock.calls[0][0]);
    expect(consume.mock.calls[0][0].lines).toEqual([{ productId: 'a', quantity: 2 }, { productId: 'b', quantity: 1 }]);
    expect(notifyRecordUpdateAvailable).toHaveBeenCalledWith([{ recordId: 'case' }]);
    expect(refresh).toHaveBeenCalledTimes(1);
    expect(close).toHaveBeenCalledTimes(1);
    expect(sessionStorage.length).toBe(0);
});

it('restores an uncertain request after reopening and blocks a second deduction', async () => {
    const first = await open();
    enter(first.shadowRoot.querySelector('[data-product]'), '2');
    await flush();
    consume.mockRejectedValueOnce(new Error('Disconnected'));
    first.shadowRoot.querySelector('[data-confirm]').click();
    await flush();
    first.remove();
    jest.clearAllMocks();
    const root = (await open()).shadowRoot;
    expect(root.querySelector('[data-product]').value).toBe('2');
    expect(root.querySelector('[data-confirm]').label).toBe('Retry Same Request');
    consume.mockResolvedValueOnce({ rejection: 'This request ID has already been used.' });
    root.querySelector('[data-confirm]').click();
    await flush();
    expect(root.textContent).toContain('Check related usage');
    expect(root.querySelector('[data-confirm]').disabled).toBe(true);
});
