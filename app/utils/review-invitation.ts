export function readReviewInvitation(location: string) {
  const url = new URL(location)
  const fragment = new URLSearchParams(url.hash.slice(1))
  const token = fragment.get('token') || ''
  fragment.delete('token')
  // Ne jamais accepter un secret transmis dans la requête HTTP.
  url.searchParams.delete('token')
  url.hash = fragment.toString()
  return { token, cleanPath: `${url.pathname}${url.search}${url.hash}` }
}
