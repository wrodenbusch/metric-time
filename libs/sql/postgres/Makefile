# PGXS build for the emt extension:   make install   then, in a database:   CREATE EXTENSION emt;
# sql/emt--0.1.0.sql is generated from emt.sql (the plain psql script) by gen-extension.sh.
# SPDX-License-Identifier: MIT OR Apache-2.0
EXTENSION = emt
EXTVERSION = 0.1.0
DATA = sql/emt--$(EXTVERSION).sql

PG_CONFIG ?= pg_config
PGXS := $(shell $(PG_CONFIG) --pgxs)
include $(PGXS)

sql/emt--$(EXTVERSION).sql: emt.sql gen-extension.sh
	./gen-extension.sh $(EXTVERSION)

# PGXN upload archive (the owner uploads it; nothing here publishes anything)
dist:
	git archive --format zip --prefix=emt-$(EXTVERSION)/ -o emt-$(EXTVERSION).zip HEAD:./
