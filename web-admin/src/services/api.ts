// ============================================================================
// BARREL RE-EXPORT API BRIDGE LAYER WISGO V3
// Seluruh modul API dipecah per domain fitur di src/services/api/* tanpa
// memutus satu pun import lama yang merujuk ke '../services/api'.
// ============================================================================

export * from './api/client';
export * from './api/auth';
export * from './api/destinations';
export * from './api/sos';
export * from './api/openTrips';
export * from './api/challenges';
export * from './api/reviews';
export * from './api/analytics';
