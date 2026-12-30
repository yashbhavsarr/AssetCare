import { createElement } from 'lwc';
import Assignment from 'c/technicianAssignment';
import preview from '@salesforce/apex/TechnicianAssignmentController.preview';
import confirm from '@salesforce/apex/TechnicianAssignmentController.confirm';
import { notifyRecordUpdateAvailable } from 'lightning/uiRecordApi';

jest.mock('@salesforce/apex/TechnicianAssignmentController.preview', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('@salesforce/apex/TechnicianAssignmentController.confirm', () => ({ default: jest.fn() }), { virtual: true });
jest.mock('lightning/actions', () => ({
    CloseActionScreenEvent: class extends Event { constructor() { super('close'); } }
}), { virtual: true });
jest.mock('lightning/refresh', () => ({
    RefreshEvent: class extends Event { constructor() { super('refresh'); } }
}), { virtual: true });

const details = {
    caseNumber: '00001', subject: 'Compressor fault', status: 'Ready for Assignment',
    warrantyEligibility: 'Covered', specialization: 'Air Compressors', recommendedId: 'b',
    candidates: [
        { technicianId: 'a', name: 'Arjun', code: 'TECH-001', workload: 2, capacity: 3 },
        { technicianId: 'b', name: 'Neha', code: 'TECH-002', workload: 1, capacity: 2 }
    ]
};
const flush = () => new Promise(resolve => setTimeout(resolve, 0));
function mount() {
    const element = createElement('c-technician-assignment', { is: Assignment });
    document.body.appendChild(element);
    return element;
}
async function open(data = details) {
    preview.mockResolvedValueOnce(data);
    const element = mount();
    element.recordId = 'case';
    await flush();
    return element;
}
afterEach(() => {
    while (document.body.firstChild) document.body.removeChild(document.body.firstChild);
    jest.clearAllMocks();
});

it('waits for the record ID and preselects the server recommendation without assigning', async () => {
    const element = mount();
    expect(preview).not.toHaveBeenCalled();
    expect(element.shadowRoot.querySelector('lightning-spinner')).toBeTruthy();
    preview.mockResolvedValueOnce(details);
    element.recordId = 'case';
    await flush();
    const root = element.shadowRoot;
    expect(preview).toHaveBeenCalledWith({ caseId: 'case' });
    expect(root.textContent).toContain('Compressor fault');
    expect(root.textContent).toContain('Air Compressors');
    expect(root.textContent).toContain('2 of 3 cases · 67%');
    expect(root.querySelectorAll('input')[1].checked).toBe(true);
    expect(root.querySelector('.slds-badge').textContent).toBe('Recommended');
    expect(root.querySelector('lightning-progress-bar').value).toBe(67);
    expect(confirm).not.toHaveBeenCalled();
});

it.each(['Already assigned', 'Ready for Assignment required'])('blocks confirmation for %s', async blocker => {
    const element = await open({ ...details, blocker, candidates: [] });
    expect(element.shadowRoot.textContent).toContain(blocker);
    expect(element.shadowRoot.querySelector('[data-confirm]')).toBeNull();
});

it('shows an empty state without a confirmation button', async () => {
    const element = await open({ ...details, candidates: [], recommendedId: null });
    expect(element.shadowRoot.textContent).toContain('No eligible technicians');
    expect(element.shadowRoot.querySelector('[data-confirm]')).toBeNull();
});

it('displays authorization errors and allows cancellation', async () => {
    preview.mockRejectedValueOnce({ body: { message: 'Assignment access required' } });
    const element = mount();
    const close = jest.fn();
    element.addEventListener('close', close);
    element.recordId = 'case';
    await flush();
    expect(element.shadowRoot.querySelector('[role="alert"]').textContent).toContain('Assignment access');
    element.shadowRoot.querySelector('lightning-button').click();
    expect(close).toHaveBeenCalledTimes(1);
    expect(confirm).not.toHaveBeenCalled();
});

it('confirms the selected alternative once and refreshes before closing', async () => {
    const element = await open();
    const root = element.shadowRoot;
    const close = jest.fn();
    const refresh = jest.fn();
    element.addEventListener('close', close);
    element.addEventListener('refresh', refresh);
    root.querySelector('input').click();
    let finish;
    confirm.mockImplementationOnce(() => new Promise(resolve => { finish = resolve; }));
    const submit = root.querySelector('[data-confirm]');
    submit.click();
    submit.click();
    await flush();
    expect(submit.disabled).toBe(true);
    expect(confirm).toHaveBeenCalledTimes(1);
    expect(confirm).toHaveBeenCalledWith({ caseId: 'case', technicianId: 'a' });
    expect(close).not.toHaveBeenCalled();
    finish({});
    await flush();
    expect(notifyRecordUpdateAvailable).toHaveBeenCalledWith([{ recordId: 'case' }]);
    expect(refresh).toHaveBeenCalledTimes(1);
    expect(close).toHaveBeenCalledTimes(1);
});

it('reloads stale capacity and requires a fresh confirmation', async () => {
    const element = await open();
    const root = element.shadowRoot;
    confirm.mockRejectedValueOnce({ body: { message: 'Technician at capacity' } });
    preview.mockResolvedValueOnce({ ...details, candidates: [details.candidates[0]], recommendedId: 'a' });
    root.querySelector('[data-confirm]').click();
    await flush();
    expect(root.querySelector('[role="alert"]').textContent).toContain('at capacity');
    expect(root.querySelectorAll('input')).toHaveLength(1);
    expect(root.querySelector('input').value).toBe('a');
    expect(root.querySelector('[data-confirm]').disabled).toBe(false);
    expect(confirm).toHaveBeenCalledTimes(1);
});

it('closes after a successful write even if refresh fails', async () => {
    const element = await open();
    const close = jest.fn();
    const toast = jest.fn();
    element.addEventListener('close', close);
    element.addEventListener('lightning__showtoast', toast);
    confirm.mockResolvedValueOnce({});
    notifyRecordUpdateAvailable.mockRejectedValueOnce(new Error('Refresh failed'));
    element.shadowRoot.querySelector('[data-confirm]').click();
    await flush();
    expect(close).toHaveBeenCalledTimes(1);
    expect(toast.mock.calls[0][0].detail.variant).toBe('warning');
});
