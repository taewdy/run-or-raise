export default {
  fetch(request, env) {
    const url = new URL(request.url)
    if (url.protocol === 'http:' && url.hostname === 'runorraise.msxsoftware.com') {
      url.protocol = 'https:'
      return Response.redirect(url, 301)
    }
    return env.ASSETS.fetch(request)
  }
}
