#include <stdio.h> 
#include <mpi.h>

int main(int argc, char **argv)
{
    MPI_Init(&argc, &argv); // ini
    printf("Hola Mundo");
    MPI_Finalize(); // termina
}
