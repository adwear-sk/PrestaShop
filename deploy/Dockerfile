# Production image for www.adwear.sk
# Built in CI (GitHub Actions), pushed to GHCR, pulled by the VPS.
# Multi-stage: the "build" stage runs composer + the asset build (needs Node);
# the final stage ships only the runnable result (no Node, no dev deps).

# PHP 8.4: security fixes until 2028-12-31 (8.1 lost them at the end of 2025).
# 8.5 is out of reach while phpoffice/phpspreadsheet pins php <8.5.
ARG VERSION="8.4-apache"

# ---------------------------------------------------------------------------
# Stage 1 — build: composer install --no-dev + ./tools/assets/build.sh all
# ---------------------------------------------------------------------------
FROM prestashop/base:${VERSION} AS build

ARG NODE_VERSION=20.19.5
# Unguessable back-office folder name, injected from a CI secret (never committed
# — the repo is public). Defaults to admin-dev so local/plain builds are unchanged.
ARG ADMIN_FOLDER=admin-dev
ENV COMPOSER_ALLOW_SUPERUSER=1

# Node (for the PrestaShop asset build) + composer
RUN curl -fsSL https://deb.nodesource.com/setup_20.x | bash - \
  && apt-get install -y --no-install-recommends nodejs \
  && rm -rf /var/lib/apt/lists/*
RUN php -r "copy('https://getcomposer.org/installer','/tmp/c.php');" \
  && php /tmp/c.php --install-dir=/usr/local/bin --filename=composer \
  && rm -f /tmp/c.php

WORKDIR /var/www/html
COPY . .

# Rename the back-office folder to the unguessable name BEFORE building, so the
# admin assets compile under the final path and nothing references admin-dev.
# PrestaShop derives _PS_ADMIN_DIR_ from the folder itself, so the rename is
# transparent to the app once the prod cache is rebuilt (done on deploy).
RUN if [ -n "$ADMIN_FOLDER" ] && [ "$ADMIN_FOLDER" != "admin-dev" ] && [ -d admin-dev ]; then \
      mv admin-dev "$ADMIN_FOLDER"; \
    fi

# Native modules + the Classic theme are pulled here (they are gitignored in
# the repo and resolved from packagist as prestashop/* packages).
RUN COMPOSER_PROCESS_TIMEOUT=600 COMPOSER_IPRESOLVE=4 \
    composer install --no-dev --optimize-autoloader --no-interaction --prefer-dist --no-progress

# Build admin + front assets (admin BO assets are NOT committed, so this is
# required). build.sh reads ADMIN_DIR (default admin-dev) to locate the BO theme.
RUN ADMIN_DIR="${ADMIN_FOLDER}" ./tools/assets/build.sh all --force

# ---------------------------------------------------------------------------
# Stage 2 — runtime: plain Apache + the built app. No auto-install.
# ---------------------------------------------------------------------------
FROM prestashop/base:${VERSION}

# Production PHP tuning (opcache on, errors off, etc.)
COPY deploy/php-prod.ini /usr/local/etc/php/conf.d/zz-adwear-prod.ini

# Apache sees every request as coming from Caddy. Take the client IP from the
# X-Forwarded-For header Caddy sets (it replaces any client-sent value), so the
# access log and REMOTE_ADDR carry the real visitor address.
RUN a2enmod remoteip \
  && printf '%s\n' \
    'RemoteIPHeader X-Forwarded-For' \
    'RemoteIPInternalProxy 172.16.0.0/12' \
    'LogFormat "%a %l %u %t \"%r\" %>s %O \"%{Referer}i\" \"%{User-Agent}i\"" combined' \
    > /etc/apache2/conf-available/remoteip.conf \
  && a2enconf remoteip

# Cap Apache at 24 mod_php workers. The default 150 met MySQL's 151 connection
# limit, so a flood used up every DB connection (peak 152 on 2026-11-10) and each
# worker can take memory_limit 512M on a 3.7 GB box. Extra requests now queue
# in the listen backlog instead. 24 is provisional until perf-load-test sets it.
# Recycling workers every 1000 requests bounds slow leaks. ServerTokens and
# ServerSignature stop the Apache and Debian versions leaking in headers and error pages.
RUN printf '%s\n' \
    '<IfModule mpm_prefork_module>' \
    '    StartServers            4' \
    '    MinSpareServers         4' \
    '    MaxSpareServers         8' \
    '    ServerLimit             24' \
    '    MaxRequestWorkers       24' \
    '    MaxConnectionsPerChild  1000' \
    '</IfModule>' \
    > /etc/apache2/mods-available/mpm_prefork.conf \
  && sed -i -e 's/^ServerTokens .*/ServerTokens Prod/' -e 's/^ServerSignature .*/ServerSignature Off/' \
    /etc/apache2/conf-available/security.conf \
  && grep -q '^ServerTokens Prod' /etc/apache2/conf-available/security.conf \
  && grep -q '^ServerSignature Off' /etc/apache2/conf-available/security.conf

# Copy the fully built application from the build stage.
COPY --from=build --chown=www-data:www-data /var/www/html /var/www/html

WORKDIR /var/www/html

# Nothing a live shop needs: the web installer (reachable at /install-dev/ until
# 2026-11-11), the git metadata and repo-only files. Caddy also refuses these
# paths, so an image built before this line stays covered.
# Until 2026-12-04 the image also served deploy/, tests/ and dev tools; worst was
# tools/foreignkeyGenerator/foreign.php, which rewrites the live schema on one
# anonymous GET (sec-deploy-files-exposed). Nothing at runtime reads them: crons and
# deploy/sql are copied to /opt/adwear by CI. tools/profiling stays
# (config.inc.php includes it when profiling is on), and docs/ stays because the BO
# import page reads its sample files from disk; adwear-deny.conf below closes it to HTTP.
RUN rm -rf install-dev .git .github docker-compose.yml Makefile bin/worktree.sh bin/pull-prod.sh bin/backup-pull.sh bin/smoke.sh bin/e2e.sh tests/e2e \
    deploy tests tools/build tools/assets tools/foreignkeyGenerator \
    .ai .claude .cursor .windsurf .docker .editorconfig .gitignore .t9n.yml .php-cs-fixer.dist.php .header-stamp-* \
    ./*.md INSTALL.txt rector.php package-lock.json phpstan*.neon* docker-compose*.yml* \
    themes/webpack.config.js themes/package.json themes/package-lock.json themes/.eslintrc.js themes/.eslintignore

# Second layer for what has to stay on disk (docs/) and in case a path above
# comes back unnoticed. 403 here; Caddy answers 404 for the same paths. LocationMatch is applied after .htaccess, so it also beats
# the "Require all granted" in docs/csv_import/.htaccess. PHP still reads the files.
RUN printf '%s\n' \
    '<LocationMatch "^/(deploy|tests|docs|tools/(build|assets|foreignkeyGenerator))(/|$)">' \
    '    Require all denied' \
    '</LocationMatch>' \
    '<LocationMatch "^/(rector\.php|INSTALL\.txt|package-lock\.json|docker-compose[^/]*|phpstan[^/]*|themes/(webpack\.config\.js|package(-lock)?\.json|\.eslint[^/]*))$">' \
    '    Require all denied' \
    '</LocationMatch>' \
    > /etc/apache2/conf-available/adwear-deny.conf \
  && a2enconf adwear-deny \
  && apache2ctl -t

# Production mode: the develop branch defaults _PS_MODE_DEV_ to true. Force it
# off so the live store never runs in debug mode (no stack traces, faster).
# Read-only and root-owned, so PrestaShop's debug switches can't write it: on
# 2026-12-04 the BO 500 page's "enable debug mode" button rewrote it on prod and
# turning it off in the BO did not save. DebugMode/DebugProfiling now report "no
# write access" (the 500 page just redirects; BO Performance can't switch debug or
# profiling on), and debug on prod needs an image change. config/ itself stays
# www-data's (PS writes config/xml, config/themes), so other code could still
# replace the file; integrity.sh watches it. config/ is in the image layer, not a
# volume, so each release brings the lock back. A core upgrade (autoupgrade runs as
# www-data) must unlock it first, as root in the old container:
# chown www-data:www-data config/defines.inc.php && chmod 644 config/defines.inc.php
RUN sed -i "s/define('_PS_MODE_DEV_', true)/define('_PS_MODE_DEV_', false)/" config/defines.inc.php \
  && chown root:root config/defines.inc.php && chmod 444 config/defines.inc.php

# Trust the reverse proxy (Caddy) so PrestaShop sees HTTPS behind TLS
# termination. Under Apache/mod_php the docker-compose env var is NOT exposed
# to PHP's $_SERVER, and the shipped .env sets PS_TRUSTED_PROXIES empty — so
# Symfony's $request->isSecure() returns false and the BO refuses login with
# "you cannot connect to the back office until SSL is activated". Setting it in
# .env.local (loaded by PrestaShop's Dotenv cascade, overriding .env) fixes it.
# REMOTE_ADDR, not Caddy's subnet: mod_remoteip (above) swaps REMOTE_ADDR for the
# visitor's IP, so a subnet never matches and the 9.2 BO dies with "Infinite
# redirection detected" (2026-11-16). Safe: app has no published port, only Caddy
# reaches it, and Caddy overwrites X-Forwarded-For/Proto/Host.
RUN echo "PS_TRUSTED_PROXIES=REMOTE_ADDR" > .env.local \
  && chown www-data:www-data .env.local

# mails/ is a named volume, which hides the image's mails/themes (the git-managed
# mail layouts). Keep a copy outside it so the deploy can sync them in.
RUN cp -a mails/themes /usr/local/share/adwear-mail-themes

# app/config is a named volume too (it holds parameters.php), which hid every
# upstream config change from prod. Same fix: a copy the deploy syncs in. The
# per-instance parameters files are never part of it.
RUN cp -a app/config /usr/local/share/adwear-app-config \
  && rm -f /usr/local/share/adwear-app-config/parameters.php /usr/local/share/adwear-app-config/parameters.yml

# The directories PrestaShop writes to at runtime are mounted as volumes in
# docker-compose; make sure their mount points are owned by www-data.
RUN mkdir -p img upload download var mails app/config \
  && chown -R www-data:www-data img upload download var mails app/config

# prestashop/base's default CMD starts Apache on :80. No docker_run_git.sh,
# so the container never tries to (re)install or rebuild on boot.
EXPOSE 80
