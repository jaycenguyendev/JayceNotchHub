.PHONY: app run debug clean

app:
	./scripts/build-app.sh release

debug:
	./scripts/build-app.sh debug

run: app
	-pkill -x JayceNotchHub
	open build/JayceNotchHub.app

clean:
	rm -rf .build build
