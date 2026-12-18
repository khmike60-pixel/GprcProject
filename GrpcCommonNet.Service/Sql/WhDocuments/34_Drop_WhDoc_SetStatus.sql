-- 34. Удаление старой процедуры WhDoc_SetStatus (один переход за вызов).
--     Запускать после того, как сервер обновлён: он вызывает WhDoc_GetStatusMarks / WhDoc_SetStatuses.
--     Триггеры не затрагиваются.

DROP PROCEDURE IF EXISTS cwatis.WhDoc_SetStatus;
