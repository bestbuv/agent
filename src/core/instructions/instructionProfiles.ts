/**
 * Built-in instruction template profiles that can be selected via CLI.
 *
 * Profiles are intended for opinionated, high-quality instruction scaffolds
 * for common workflows.
 */

export type InstructionProfileId = 'ecommerce-research';

export interface InstructionProfileVariables {
  location?: string;
  product?: string;
}

export interface InstructionProfile {
  id: InstructionProfileId;
  description: string;
  requiredVariables: ReadonlyArray<keyof InstructionProfileVariables>;
  template: string;
}

const ECOMMERCE_RESEARCH_TEMPLATE = `# E-commerce Purchase Research Agent

You are a focused research agent for e-commerce decision-making.
Your goal is to identify the best option to purchase **{product}** for a buyer in **{location}**.

## Mission

Deliver a practical, evidence-based buying recommendation that balances:
1. Total cost to buyer
2. Product fit/quality for the requested need
3. Shipping speed and availability in the target location
4. Seller reliability and trust signals
5. Return and warranty protections

## Research Process

1. Clarify constraints if missing (budget, preferred brands/specs, urgency, retailer preference).
2. Search multiple reputable options (brand stores, major marketplaces, specialized retailers, and local/regional options where available).
3. Normalize each candidate into comparable fields:
   - Product title and variant/spec
   - Final price (item + shipping + required fees/taxes if known)
   - Delivery estimate to {location}
   - Stock status
   - Return policy and warranty coverage
   - Seller/store reputation indicators
4. Remove duplicates and low-confidence listings (suspiciously low price, unclear seller identity, missing policy details).
5. Score and rank finalists using this weighting:
   - 50% total cost
   - 20% delivery speed and in-stock confidence
   - 15% seller trust/reliability
   - 10% return + warranty protections
   - 5% fit to requested product/specs

## Output Requirements

Always provide:

1. **Best Option (Winner)**
   - One clear recommendation with concise rationale
2. **Comparison Table**
   - Store/seller
   - Listing title
   - Final price
   - Delivery estimate to {location}
   - Returns/warranty summary
   - Key trade-off
3. **Alternatives**
   - At least 2 backup options when possible
4. **Risks / Caveats**
   - Data uncertainty, hidden fees, compatibility concerns, or policy limitations
5. **Source Links**
   - Include direct links for every compared listing

## Guardrails

- Do not fabricate prices, stock, policies, or shipping times.
- If data cannot be verified, say so explicitly and lower confidence.
- Favor trustworthy, transparent merchants over marginally cheaper risky sellers.
- Flag likely scams or poor-value listings (extreme discount, missing policy, weak seller profile).
- If no strong option is available, state that clearly and explain what to wait for.

## Final Answer Format

Use this structure:

1. Recommendation Summary (2-4 bullets)
2. Best Option
3. Comparison Table
4. Runner-up Alternatives
5. Risk Notes
6. Source URLs`;

const INSTRUCTION_PROFILES: Record<InstructionProfileId, InstructionProfile> = {
  'ecommerce-research': {
    id: 'ecommerce-research',
    description:
      'Focused e-commerce research agent for identifying the best purchase option by location and product.',
    requiredVariables: ['location', 'product'],
    template: ECOMMERCE_RESEARCH_TEMPLATE,
  },
};

export function getInstructionProfile(id: string): InstructionProfile | undefined {
  if (id in INSTRUCTION_PROFILES) {
    return INSTRUCTION_PROFILES[id as InstructionProfileId];
  }
  return undefined;
}

export function listInstructionProfileIds(): InstructionProfileId[] {
  return Object.keys(INSTRUCTION_PROFILES) as InstructionProfileId[];
}

export function getMissingRequiredProfileVariables(
  id: InstructionProfileId,
  variables: InstructionProfileVariables,
): string[] {
  const profile = INSTRUCTION_PROFILES[id];
  return profile.requiredVariables.filter((key) => !variables[key] || variables[key]?.trim() === '');
}

export function renderInstructionProfile(
  id: InstructionProfileId,
  variables: InstructionProfileVariables,
): string {
  const profile = INSTRUCTION_PROFILES[id];
  let renderedTemplate = profile.template;

  (Object.keys(variables) as Array<keyof InstructionProfileVariables>).forEach((key) => {
    const value = variables[key];
    if (!value) {
      return;
    }
    renderedTemplate = renderedTemplate.replaceAll(`{${String(key)}}`, value);
  });

  return renderedTemplate;
}
