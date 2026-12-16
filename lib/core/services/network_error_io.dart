import 'dart:io';

bool isSocketNetworkError(Object error) => error is SocketException;
