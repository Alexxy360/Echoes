export const queryCanonical = value => JSON.stringify(value && typeof value === "object" ? Array.isArray(value) ?
  value.map(item => JSON.parse(queryCanonical(item))) : Object.fromEntries(Object.keys(value).sort().map(key =>
    [key, JSON.parse(queryCanonical(value[key]))])) : value);
