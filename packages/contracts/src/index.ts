/** Shared API contract types. Kept dependency-free so both sides can import them. */
export interface HealthResponse {
  status: 'ok';
  service: 'tallylane-api';
}

export const API_ROUTES = {
  health: '/health',
} as const;
