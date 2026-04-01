#!/bin/bash

ZOLA_VERSION=0.22.1
PLATFORM=x86_64-unknown-linux
ZOLA_BINARY_TARBALL=zola-v$ZOLA_VERSION-$PLATFORM-gnu.tar.gz

echo "Installing Zola v$ZOLA_VERSION for $PLATFORM"

if [ -x "$(command -v zola)" ]; then
    INSTALLED_ZOLA_VERSION=$(zola --version | awk '{print $2}')
    if [ "$INSTALLED_ZOLA_VERSION" == "$ZOLA_VERSION" ]; then
        echo "Zola v$ZOLA_VERSION is already installed."
        exit 0
    else
        echo "A different version of Zola is installed (v$INSTALLED_ZOLA_VERSION). Updating to v$ZOLA_VERSION..."
    fi
fi

if [ ! -f $ZOLA_BINARY_TARBALL ]; then
    echo "Downloading Zola binary tarball..."
    wget https://github.com/getzola/zola/releases/download/v$ZOLA_VERSION/$ZOLA_BINARY_TARBALL
fi

if [ -x "$(command -v zola)" ]; then
    echo "Removing existing Zola installation..."
    sudo rm $(which zola)
fi

if [ ! -x "$(command -v zola)" ]; then
    echo "Installing Zola..."
    sudo tar xf $ZOLA_BINARY_TARBALL -C /usr/local/bin zola
    zola --version
fi

echo "Zola v$ZOLA_VERSION installation complete."
rm $ZOLA_BINARY_TARBALL

echo "You can now use Zola by running 'zola' in your terminal."