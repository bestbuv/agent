import { describe, expect, it } from 'vitest';

import {
  getInstructionProfile,
  getMissingRequiredProfileVariables,
  listInstructionProfileIds,
  renderInstructionProfile,
} from './instructionProfiles.js';

describe('instructionProfiles', () => {
  it('should list the ecommerce-research profile', () => {
    expect(listInstructionProfileIds()).toContain('ecommerce-research');
  });

  it('should return undefined for unknown profiles', () => {
    expect(getInstructionProfile('unknown-profile')).toBeUndefined();
  });

  it('should report required variable gaps', () => {
    const missing = getMissingRequiredProfileVariables('ecommerce-research', {
      location: '',
      product: 'Nintendo Switch OLED',
    });

    expect(missing).toEqual(['location']);
  });

  it('should render profile template placeholders', () => {
    const rendered = renderInstructionProfile('ecommerce-research', {
      location: 'Berlin, Germany',
      product: 'Nintendo Switch OLED',
    });

    expect(rendered).toContain('Nintendo Switch OLED');
    expect(rendered).toContain('Berlin, Germany');
    expect(rendered).not.toContain('{location}');
    expect(rendered).not.toContain('{product}');
  });
});
