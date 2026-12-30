import type { Catalog } from '~/types/api'

export function useCatalog() {
  return useFetch<{ data: Catalog }>('/api/catalog', { key: 'public-catalog' })
}

export function apiMessage(error: unknown) {
  const e = error as { statusCode?: number; status?: number; response?: { status?: number } }
  const status = e?.statusCode || e?.status || e?.response?.status
  if (status === 503) return 'Le service est en cours de configuration. Aucun envoi ne peut être confirmé pour le moment. Réessayez plus tard.'
  if (status === 429) return 'Trop de tentatives rapprochées. Patientez avant de réessayer.'
  if (status === 400) return 'Vérifiez les champs. Le lien d’invitation ou les options choisies peuvent ne plus être valides.'
  if (status === 401 || status === 403) return 'Accès refusé. Vérifiez votre session, votre double authentification et vos droits administrateur.'
  return 'Le service n’a pas pu confirmer l’opération. Votre saisie est conservée. Vérifiez votre connexion avant de réessayer.'
}

export function publicPhoto(value: string | undefined) {
  if (!value) return undefined
  try { const url = new URL(value); return url.protocol === 'https:' ? url.href : undefined } catch { return undefined }
}
