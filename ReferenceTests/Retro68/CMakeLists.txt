cmake_minimum_required(VERSION 3.16)
project(GraphiteReferenceTests C CXX)

add_application(EqualStringCapture EqualStringCapture.c)
add_application(FileManagerCapture FileManagerCapture.c)
add_application(RelStringCapture RelStringCapture.c)
add_application(CatalogOrderCapture CatalogOrderCapture.c)
