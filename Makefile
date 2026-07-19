# This Makefile contains routine tasks to perform on the scripts in this project.

SRC_DIR ?= src

.PHONY: chmod-my-scripts lint
chmod-my-scripts:
	@echo "Setting user/group executable on 'my-*' files under $(SRC_DIR)..."
	find "$(SRC_DIR)" -type f -name "my-*" -exec chmod ug+x {} \;

