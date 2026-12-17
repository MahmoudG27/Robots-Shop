# stable branch (even minor); rebuilds pick up its latest patch release
FROM nginx:1.30-alpine

# pull Alpine security fixes released after the base image was built
# (e.g. busybox) so Trivy's HIGH/CRITICAL gate passes
RUN apk upgrade --no-cache

RUN rm /etc/nginx/conf.d/default.conf
COPY nginx.conf /etc/nginx/nginx.conf
COPY default.conf.template /etc/nginx/templates/default.conf.template
COPY entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh

COPY static /usr/share/nginx/html

# Run as the unprivileged nginx user (uid 101). Port 8080 needs no root; the
# entrypoint must be able to write the rendered config, and nginx its temp dirs.
RUN chown -R nginx:nginx /etc/nginx/conf.d /var/cache/nginx
USER nginx

EXPOSE 8080

HEALTHCHECK --interval=30s --timeout=3s --retries=2 \
  CMD wget -q --spider http://127.0.0.1:8080/health || exit 1

ENTRYPOINT ["/entrypoint.sh"]
