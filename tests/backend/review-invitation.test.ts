import { describe, expect, it } from 'vitest'
import { readReviewInvitation } from '../../app/utils/review-invitation'

describe('confidentialité du lien d’avis', () => {
  it('lit le jeton dans le fragment et le retire de l’URL visible', () => {
    expect(readReviewInvitation('https://mongarssur.test/avis?lang=fr#token=secret&section=avis'))
      .toEqual({ token: 'secret', cleanPath: '/avis?lang=fr#section=avis' })
  })
  it('refuse un jeton dans la requête HTTP et le retire de l’URL', () => {
    expect(readReviewInvitation('https://mongarssur.test/avis?token=secret&lang=fr'))
      .toEqual({ token: '', cleanPath: '/avis?lang=fr' })
  })
  it('ne conserve pas les paramètres de jeton dupliqués', () => {
    expect(readReviewInvitation('https://mongarssur.test/avis?token=ancien#token=secret&token=autre'))
      .toEqual({ token: 'secret', cleanPath: '/avis' })
  })
  it('laisse possible une saisie manuelle sans lien d’invitation', () => {
    expect(readReviewInvitation('https://mongarssur.test/avis'))
      .toEqual({ token: '', cleanPath: '/avis' })
  })
})
