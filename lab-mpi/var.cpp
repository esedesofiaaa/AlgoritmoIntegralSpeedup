#include <iostream.h>
#include <math.h>
#include <mpi.h>

int main(int argc, char **argv)
{
    int minodo, totalnodos;
    MPI_Init(&argc, &argv);
    MPI_Comm_size(MPI_COMM_WORLD, &totalnodos);

    MPI_Comm_rank(MPI_COMM_WORLD, &minodo);
    cout << "Estoy en el procesador " << minodo;
    cout << " de un total de " << totalnodos << endl;
    MPI_Finalize();
}