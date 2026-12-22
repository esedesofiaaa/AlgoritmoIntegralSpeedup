#include <iostream.h>
int main(int argc, char **argv)
{
    int suma, i;
    suma = 0;
    for (i = 1; i <= 1000; i++)
    {
        suma = suma + i;
    }
    cout << “La suma de 1 a 1000 es : " << suma << endl;
}