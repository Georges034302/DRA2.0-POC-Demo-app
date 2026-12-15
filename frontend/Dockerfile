FROM nginx:alpine

RUN apk add --no-cache curl

# Rendered to /etc/nginx/nginx.conf at container start by the base image's built-in
# envsubst templating (20-envsubst-on-templates.sh), substituting ${BACKEND_URL}.
COPY nginx.conf.template /etc/nginx/templates/nginx.conf.template
COPY static /app/static
COPY templates /app/templates

ENV NGINX_ENVSUBST_OUTPUT_DIR=/etc/nginx
ENV BACKEND_URL=http://backend:5000

EXPOSE 80

HEALTHCHECK --interval=30s --timeout=10s --start-period=5s --retries=3 \
    CMD curl -f http://localhost/health || exit 1

CMD ["nginx", "-g", "daemon off;"]
