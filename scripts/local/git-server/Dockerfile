# A read-only Git server for the local cluster. Changes arrive through "docker exec", never over
# the network, so no pod can change what Argo CD deploys.
FROM alpine:3.23@sha256:469c9ea410b9215eaee7976ba6c0639039b444be8e5d638f7abbada189971eb2
RUN apk add --no-cache git git-daemon lighttpd \
  && adduser -D -u 1000 git \
  && git init --bare --initial-branch=main /srv/git/platform.git \
  && git -C /srv/git/platform.git config http.receivepack false \
  && chown -R git:git /srv/git
COPY lighttpd.conf /etc/lighttpd/lighttpd.conf
USER git
EXPOSE 8080
CMD ["lighttpd", "-D", "-f", "/etc/lighttpd/lighttpd.conf"]
