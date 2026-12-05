# The Command Line Tools ship Swift Testing outside the default search paths.
CLT_DEV := /Library/Developer/CommandLineTools/Library/Developer
TEST_FLAGS := $(if $(wildcard $(CLT_DEV)/Frameworks/Testing.framework),\
	-Xswiftc -F -Xswiftc $(CLT_DEV)/Frameworks \
	-Xlinker -F -Xlinker $(CLT_DEV)/Frameworks \
	-Xlinker -rpath -Xlinker $(CLT_DEV)/Frameworks \
	-Xlinker -rpath -Xlinker $(CLT_DEV)/usr/lib)

.PHONY: app install test run clean

app:
	scripts/build-app.sh

install:
	scripts/build-app.sh --install

test:
	swift test $(TEST_FLAGS)

run: app
	open build/w-wap.app

clean:
	rm -rf .build build
