import 'package:flutter/foundation.dart';

/// Sinal global de "os dados mudaram, recarregue".
///
/// Usado para que TODAS as telas do app (Dashboard, Clientes,
/// Operações/Cheques, Parcelas — tanto no TrocaContas quanto no
/// TrocaCheque) fiquem atualizadas em tempo real assim que qualquer
/// operação, cliente, parcela ou cheque é criado, editado, pago ou
/// removido — mesmo em telas que estão "por trás" (guardadas vivas pelo
/// IndexedStack da barra inferior, sem estarem visíveis no momento).
///
/// Cada `FinanceiroApi`/`ChequeApi` chama [DataRefreshBus.notify] depois
/// de qualquer mutação bem-sucedida (ver services), e cada tela com uma
/// função `_carregar()` se inscreve no bus (`addListener`) para
/// recarregar sozinha quando o sinal chega — sem precisar que o usuário
/// puxe para atualizar manualmente.
class DataRefreshBus extends ChangeNotifier {
  DataRefreshBus._();
  static final DataRefreshBus instance = DataRefreshBus._();

  /// Chamado por FinanceiroApi/ChequeApi após criar, editar, pagar ou
  /// remover qualquer registro.
  void notify() => notifyListeners();
}
