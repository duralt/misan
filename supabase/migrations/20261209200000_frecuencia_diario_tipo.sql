-- DB30 (1/2): frecuencia «diario». Un valor nuevo de enum no se puede usar en la transacción que lo crea: se usa en la migración siguiente.
alter type public.frecuencia_san add value if not exists 'diario';
