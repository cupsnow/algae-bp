hello: hello.c
	$(CC) $(CPPFLAGS) $(CFLAGS) $< $(LDFLAGS) -o $@

.PHONY: install
install: hello
	install -Dm755 hello "$(DESTDIR)/usr/bin/hello"
