FROM nginx:alpine

LABEL org.opencontainers.image.title="E-commerce app proxy" \
      org.opencontainers.image.version="1.4.2" \
      org.opencontainers.image.description="Proxy for E-commerce App"

COPY nginx.conf /etc/nginx/conf.d/default.conf

EXPOSE 80