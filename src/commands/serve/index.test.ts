import { describe, expect, it } from 'vitest';

import { serverOptions } from './index.js';

describe('serve command option definitions', () => {
  it('should expose built-in instructions profile options', () => {
    expect(serverOptions['instructions-profile']).toBeDefined();
    expect(serverOptions['instructions-profile'].choices).toContain('ecommerce-research');
    expect(serverOptions['profile-location']).toBeDefined();
    expect(serverOptions['profile-product']).toBeDefined();
  });
});
