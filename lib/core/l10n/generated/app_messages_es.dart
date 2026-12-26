// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_messages.dart';

// ignore_for_file: type=lint

/// The translations for Spanish Castilian (`es`).
class AppMessagesEs extends AppMessages {
  AppMessagesEs([String locale = 'es']) : super(locale);

  @override
  String get chatContinuationSpendCredit => 'Continuar con 1 crédito';

  @override
  String get chatContinuationWaiting => 'Esperando su respuesta';

  @override
  String get rewardVideoNoAdsTitle => 'No hay anuncios disponibles';

  @override
  String get appOpeningHistae => 'Histae';

  @override
  String get mainNavigationBarFeed => 'Feed';

  @override
  String get mainNavigationBarMatches => 'Matches';

  @override
  String get mainNavigationBarProfile => 'Perfil';

  @override
  String get welcomePageTimeReciprocityConsent =>
      'A su ritmo. Siempre entre dos.';

  @override
  String get appStringsGoodToSeeYouAgain => 'Nos alegra verte de nuevo.';

  @override
  String get appStringsWithConfidence => 'Con toda confianza.';

  @override
  String get appStringsSignIn => 'Iniciar sesión';

  @override
  String get appStringsCreateMyAccount => 'Crear mi cuenta';

  @override
  String get appStringsIAlreadyHaveAnAccount => 'Ya tengo una cuenta';

  @override
  String get appStringsVerifyYourNumberWithACode =>
      'Su número permanece privado. Un código por SMS le permitirá crear su cuenta o volver a entrar.';

  @override
  String get appStringsCompleteTheRequiredChoicesIndicatedBy =>
      'Antes de continuar, lea los documentos y complete las opciones necesarias.';

  @override
  String get appStringsWorking => 'Un momento…';

  @override
  String get appStringsRequestACode => 'Solicitar un código';

  @override
  String get appStringsRequestANewCode => 'Solicitar otro código';

  @override
  String get appStringsResumeThePreviousRequest => 'Reintentar la solicitud';

  @override
  String get appStrings6DigitVerificationCode =>
      'Código de verificación de 6 dígitos';

  @override
  String get appStringsVerifyCode => 'Verificar código';

  @override
  String get appStringsChangeNumber => 'Cambiar número';

  @override
  String get appStringsYourRequestWasAcceptedThisDoes =>
      'Hemos recibido su solicitud. Introduzca el código cuando lo reciba.';

  @override
  String get appStringsVerificationCouldNotBeConfirmedRequest =>
      'No hemos podido completar el acceso. Solicite un nuevo código para volver a intentarlo.';

  @override
  String get appStringsCheckingYourSession => 'Estamos recuperando su sesión…';

  @override
  String get appStringsYourSessionIsUnavailable =>
      'Tu sesión no está disponible';

  @override
  String get appStringsSignOut => 'Cerrar sesión';

  @override
  String get appStringsYourChoicesAndPrivacy => 'Tus opciones y tu privacidad';

  @override
  String get appStringsYourConsents => 'Tus consentimientos';

  @override
  String get appStringsFindTheTermsOfUseAnd =>
      'Consulta las condiciones de uso y el aviso de privacidad. Puedes modificar por separado tu consentimiento sobre los datos sensibles y la ubicación.';

  @override
  String get appStringsSaveMyChoices => 'Guardar mis opciones';

  @override
  String get appStringsWithdrawMyConsent => 'Retirar mi consentimiento';

  @override
  String get appStringsConfirmWithdrawal => 'Confirmar retirada';

  @override
  String get appStringsCancel => 'Cancelar';

  @override
  String get appStringsTheDocumentCouldNotBeOpened =>
      'No se ha podido abrir el documento. Comprueba tu conexión e inténtalo de nuevo.';

  @override
  String get appStringsReadDocument => 'Leer el documento';

  @override
  String get appStringsTheDocumentsHaveChangedReadThe =>
      'Los documentos han cambiado. Lee las nuevas versiones antes de confirmar tus opciones.';

  @override
  String get appStringsYourChoicesHaveBeenSaved =>
      'Tus opciones se han guardado.';

  @override
  String get appStringsYourHistaeSpace => 'Mi perfil';

  @override
  String get appStringsEnterAValidFrenchPhoneNumber =>
      'Introduce un número francés válido.';

  @override
  String get appStringsEnterTheSixDigitsOfThe =>
      'Introduce los seis dígitos del código recibido.';

  @override
  String get appStringsTheCodeIsInvalidOrHas =>
      'El código no es válido o ha caducado.';

  @override
  String get appStringsTheSmsCouldNotBeSent =>
      'No se ha podido enviar el SMS. Puede retomar el envío.';

  @override
  String get appStringsSmsDeliveryIsUncertainTheCode =>
      'No hemos podido comprobar el envío. El código aún puede llegar: puede introducirlo o retomar el envío.';

  @override
  String get appStringsThisRequestNoLongerMatchesIts =>
      'Ya no se puede retomar esta solicitud. Solicite un nuevo código.';

  @override
  String get appStringsThisAccountIsUnavailable =>
      'Esta cuenta no está disponible.';

  @override
  String get appStringsTakeYourTimeToMeet => 'Conocerse sin prisas.';

  @override
  String get appStringsDiscoverSomeoneThroughTheirWordsPhotos =>
      'Un detalle que le hace sonreír. Una respuesta que despierta curiosidad. Aquí, las palabras van antes que las fotos, que ambos deciden revelar.';

  @override
  String get appStringsHistaePlans => 'Los planes Histae';

  @override
  String get appStringsExplorePlansAndTheirConditionsRevealing =>
      'Consulta los planes y sus condiciones. Revelar las fotos siempre requiere un acuerdo mutuo.';

  @override
  String get appStringsViewYourSubscriptionAndSignUp =>
      'Consulta tu suscripción y las opciones para suscribirte desde tu perfil.';

  @override
  String get appStringsLoadingPlans => 'Cargando planes…';

  @override
  String get appStringsNoPlansAvailable => 'No hay planes disponibles';

  @override
  String get appStringsPlansAreCurrentlyUnavailable =>
      'Los planes no están disponibles por ahora.';

  @override
  String get appStringsTryAgain => 'Reintentar';

  @override
  String get appStringsServiceNotConfigured => 'Servicio sin configurar';

  @override
  String get appStringsTheServiceIsNotYetConfigured =>
      'El servicio aún no está configurado para esta versión de la app.';

  @override
  String get appStringsUnableToLoadPlans => 'No se pueden cargar los planes';

  @override
  String get appStringsConnectionUnavailable => 'Conexión no disponible';

  @override
  String appStringsTryAgainInS(Object arg0) {
    return 'Puedes reintentar en $arg0 s';
  }

  @override
  String appStringsRequestReference(Object arg0) {
    return 'Referencia de la solicitud: $arg0';
  }

  @override
  String appStringsCreditsIncludedPerWeek(Object arg0) {
    return 'Créditos incluidos por semana: $arg0';
  }

  @override
  String appStringsContinuationsPerWeekUpTo(Object arg0) {
    return 'Continuaciones por semana: $arg0 como máximo';
  }

  @override
  String get appStringsNoWeeklyLimitOnContinuations =>
      'Continuaciones sin límite semanal';

  @override
  String appStringsMaximumVideoCreditBalance(Object arg0) {
    return 'Reserva máxima de créditos de vídeos: $arg0';
  }

  @override
  String get appStringsAdsRemoved => 'Sin anuncios';

  @override
  String get appStringsAdsNotRemoved => 'Con anuncios';

  @override
  String get appStringsVideoRewardsEnabledForThisPlan =>
      'Recompensas por vídeos activadas para este plan';

  @override
  String get appStringsVideoRewardsUnavailableForThisPlan =>
      'Recompensas por vídeos no disponibles para este plan';

  @override
  String get appStringsMutualPhotoReveal => 'Revelación mutua de fotos';

  @override
  String get appStringsContinueAConversation => 'Continuar una conversación';

  @override
  String get appStringsOptionalVideoRewards =>
      'Recompensas de vídeos voluntarios';

  @override
  String get appStringsAdFree => 'Sin publicidad';

  @override
  String get appStringsChatDuringTheInitialPeriodThen =>
      'Conversad durante el periodo inicial y, después, tras vuestro acuerdo mutuo para continuar.';

  @override
  String get appStringsPhotosAreRevealedAfterYouBoth =>
      'Las fotos se revelan cuando ambos aceptáis.';

  @override
  String get appStringsEachPersonAgreesSeparatelyAndUses =>
      'Cada persona da su acuerdo y utiliza sus propios derechos.';

  @override
  String get appStringsTheServerValidatesTheRewardBefore =>
      'Su crédito se añade cuando se valida la recompensa del vídeo.';

  @override
  String get appStringsThisPlanRemovesAds => 'Este plan elimina la publicidad.';

  @override
  String get appStringsSecureStorageIsUnavailableUnlockYour =>
      'El almacenamiento seguro no está disponible. Desbloquea tu dispositivo y reinténtalo. El acceso permanece cerrado.';

  @override
  String get appStringsYourSessionCannotBeRestoredWith =>
      'No se puede restaurar tu sesión con certeza. Inicia sesión con otro código.';

  @override
  String get appStringsTheServiceCannotBeReachedCheck =>
      'No podemos conectar con Histae. Compruebe su conexión e inténtelo de nuevo.';

  @override
  String get appStringsTheServiceIsTakingTooLong =>
      'Está tardando más de lo previsto. Puede volver a intentarlo.';

  @override
  String get appStringsTheServiceResponseCouldNotBe =>
      'No hemos podido leer la respuesta. Compruebe el resultado antes de volver a intentarlo.';

  @override
  String get appStringsTheServiceDidNotAcceptThe =>
      'No se ha podido completar esta acción. Revise sus datos e inténtelo de nuevo.';

  @override
  String get appStringsPleaseSignInToYourAccount =>
      'Es necesario iniciar sesión.';

  @override
  String get appStringsCompleteTheRequiredConsents =>
      'Completa los consentimientos obligatorios.';

  @override
  String get appStringsCompleteYourProfileToDiscoverPeople =>
      'Cuéntenos un poco más sobre usted antes de descubrir a otras personas.';

  @override
  String get appStringsYourAvailableAllowanceDoesNotPermit =>
      'Tu cuota disponible no permite esta acción.';

  @override
  String get appStringsThisActionIsCurrentlyNotAllowed =>
      'Esta acción no está permitida por ahora.';

  @override
  String get appStringsTheRequestedContentIsNoLonger =>
      'El contenido solicitado ya no está disponible.';

  @override
  String get appStringsThingsHaveChangedRefreshBeforeTrying =>
      'La situación ha cambiado. Actualiza antes de reintentarlo.';

  @override
  String get appStringsThisContentHasExpired => 'Este contenido ha caducado.';

  @override
  String get appStringsTheSubmittedContentExceedsTheAllowed =>
      'El contenido enviado supera el tamaño permitido.';

  @override
  String get appStringsTooManyRequestsWaitBeforeTrying =>
      'Demasiadas solicitudes. Espera antes de reintentarlo.';

  @override
  String get appStringsTheServiceIsTemporarilyUnavailable =>
      'El servicio no está disponible temporalmente.';

  @override
  String get appStringsLoadingWasInterrupted => 'Se ha interrumpido la carga.';

  @override
  String get appStringsTheServiceReturnedAnUnexpectedResponse =>
      'No hemos podido comprobar el resultado. Actualice antes de volver a intentarlo.';

  @override
  String get accountBenefitsActionsPremium => 'Premium';

  @override
  String get accountBenefitsActionsMySubscription => 'Mi suscripción';

  @override
  String get confirmationDialogConfirm => 'Confirmar';

  @override
  String get billingStringsActiveSubscription => 'Suscripción activa';

  @override
  String get billingStringsPaymentNeedsAttention =>
      'Pago pendiente de regularizar';

  @override
  String get billingStringsSubscriptionExpired => 'Suscripción caducada';

  @override
  String get billingStringsSubscriptionCanceled => 'Suscripción cancelada';

  @override
  String get billingStringsSubscriptionPaused => 'Suscripción en pausa';

  @override
  String get billingStringsYourCurrentPlan => 'Tu plan actual';

  @override
  String get billingStringsYourEntitlementsHaveBeenConfirmedBy =>
      'Histae ha confirmado tus derechos.';

  @override
  String get billingStringsASubscriptionAlreadyExistsRefreshYour =>
      'Ya existe una suscripción. Actualiza tu situación antes de continuar.';

  @override
  String get billingStringsPaymentIsTemporarilyUnavailableYourAttempt =>
      'El pago no está disponible temporalmente. Tu intento se conserva.';

  @override
  String get billingStringsConnectionInterruptedTheResultStillNeeds =>
      'Conexión interrumpida. Falta verificar el resultado; tu intento se conserva.';

  @override
  String get billingStringsPleaseWaitBeforeTryingAgain =>
      'Espera antes de reintentarlo.';

  @override
  String get billingStringsSecureStorageIsUnavailableNoNew =>
      'El almacenamiento seguro no está disponible. No se puede abrir otro pago.';

  @override
  String get billingStringsTheResponseDoesNotConfirmYour =>
      'La respuesta no permite confirmar tu situación. Actualiza antes de continuar.';

  @override
  String get billingStringsYourSubscriptionCannotBeCheckedRight =>
      'No se puede verificar tu suscripción por ahora. Reinténtalo más tarde.';

  @override
  String subscriptionPageContinueWith(Object arg0) {
    return 'Continuar con $arg0';
  }

  @override
  String get subscriptionPageFindYourPlanAndWhatIt =>
      'Consulta tu plan y lo que te ofrece. Revelar las fotos siempre requiere un acuerdo mutuo.';

  @override
  String get subscriptionPageYourSessionMustBeVerifiedTo =>
      'Es necesario verificar tu sesión para consultar la suscripción.';

  @override
  String get subscriptionPageCheckingYourSubscription =>
      'Verificando tu suscripción';

  @override
  String get subscriptionPageLastKnownStatusRefreshToConfirm =>
      'Se está comprobando el estado de tu suscripción.';

  @override
  String get subscriptionPageSignUpAndPaymentManagementAre =>
      'La suscripción y la gestión de pagos aún no están disponibles en esta versión. Puedes consultar tu plan y tus derechos existentes.';

  @override
  String get subscriptionPageManageMySubscription => 'Gestionar mi suscripción';

  @override
  String get subscriptionPagePlans => 'Los planes';

  @override
  String get subscriptionPlansLoadingPlans => 'Cargando planes';

  @override
  String get subscriptionPlansNoPlansAvailable => 'No hay planes disponibles.';

  @override
  String get subscriptionPlansRefreshPlans => 'Actualizar planes';

  @override
  String get subscriptionPlansPaymentUnavailable => 'Pago no disponible';

  @override
  String get subscriptionSummaryHistaePremium => 'Histae Premium';

  @override
  String get subscriptionSummaryHistaeFree => 'Histae Gratis';

  @override
  String get subscriptionSummaryPremiumAccessConfirmedAtTheLast =>
      'Acceso Premium confirmado en la última verificación.';

  @override
  String get subscriptionSummaryMonthlyPlan => 'Plan mensual';

  @override
  String get subscriptionSummaryAnnualPlan => 'Plan anual';

  @override
  String get subscriptionSummaryPeriodStartLabel => 'Inicio del periodo';

  @override
  String get subscriptionSummaryPeriodEndLabel => 'Fin del periodo';

  @override
  String get subscriptionSummaryCancellationScheduledForTheEndOf =>
      'Cancelación prevista al finalizar el periodo actual.';

  @override
  String subscriptionSummaryCancellationRecordedOn(Object arg0) {
    return 'Cancelación registrada el $arg0';
  }

  @override
  String get subscriptionSummaryYourPaymentNeedsAttentionTheEntitlements =>
      'Tu pago necesita regularizarse. Los derechos mostrados son los confirmados por Histae.';

  @override
  String get catalogPageAtYourPaceAtAFair => 'A tu ritmo. A un precio justo.';

  @override
  String get planCardBilledMonthlyAutomaticRenewal =>
      'Facturación mensual. Renovación automática.';

  @override
  String get planCardBilledInFullEachYearAutomatic =>
      'Un único cobro anual. Renovación automática.';

  @override
  String get planCardNoPaidSubscription => 'Sin suscripción de pago.';

  @override
  String planCardEquivalentToAbout(Object arg0) {
    return 'Equivale a unos $arg0.';
  }

  @override
  String get consentsPageYourOptionalConsents =>
      'Tus consentimientos modificables';

  @override
  String get consentsPageYourRequiredDocuments => 'Tus documentos necesarios';

  @override
  String get consentsPageWithdrawMyPreviousConsent =>
      'Retirar mi consentimiento anterior';

  @override
  String get consentControlTermsAccepted => 'Condiciones aceptadas';

  @override
  String get consentControlPrivacyNoticeRead => 'Aviso consultado';

  @override
  String get consentControlRenewalNeeded => 'Por renovar';

  @override
  String get consentStringsIAcceptTheTermsOfUse =>
      'Acepto las condiciones de uso';

  @override
  String get consentStringsIHaveReadThePrivacyNotice =>
      'He leído el aviso de privacidad';

  @override
  String get consentStringsIConsentToTheProcessingOf =>
      'Acepto explícitamente que Histae trate mi sexo declarado y mis preferencias sobre las personas buscadas para proponerme encuentros compatibles, según este documento. Sé que puedo retirar este acuerdo en cualquier momento y que el descubrimiento dejará entonces de estar disponible.';

  @override
  String get consentStringsIConsentToTheProcessingOf198 =>
      'Acepto que Histae utilice la ubicación que transmito para calcular distancias y proponerme perfiles compatibles. Sé que puedo retirar este acuerdo en cualquier momento y que el descubrimiento requerirá entonces un nuevo acuerdo y una nueva ubicación.';

  @override
  String get consentStringsTermsOfUse => 'Condiciones de uso';

  @override
  String get consentStringsPrivacyNotice => 'Aviso de privacidad';

  @override
  String get consentStringsSensitiveData => 'Datos sensibles';

  @override
  String get consentStringsWithdrawingDeletesYourSexAndPreferences =>
      'Esta retirada borra tu sexo y tus preferencias del servidor. Puede que no puedas descubrir personas. ¿Confirmas la retirada?';

  @override
  String get consentStringsWithdrawingDeletesYourLocationPresenceFrom =>
      'Esta retirada borra tu ubicación del servidor. Puede que no puedas descubrir personas. No cambia el permiso del sistema. ¿Confirmas la retirada?';

  @override
  String get rewardedVideoControllerRefreshYourBalanceToAccessVideos =>
      'Actualiza tu saldo para acceder a los vídeos.';

  @override
  String get rewardedVideoControllerPremiumLetsYouContinueWithoutCredits =>
      'Premium te permite continuar sin créditos.';

  @override
  String get rewardedVideoControllerVideoAvailabilityCouldNotBeChecked =>
      'No se ha podido comprobar la disponibilidad de vídeos.';

  @override
  String get rewardedVideoControllerVideosAreTemporarilyDisabledForYour =>
      'Los vídeos están desactivados temporalmente para tu plan.';

  @override
  String get rewardedVideoControllerYourVideoReserveIsFullUse =>
      'Tu reserva de vídeos está llena. Usa un crédito para dejar espacio.';

  @override
  String get rewardedVideoControllerVideosAreNotConfiguredForThis =>
      'Los vídeos no están configurados para esta versión.';

  @override
  String get rewardedVideoControllerTheVideoWasClosedBeforeThe =>
      'El vídeo se ha cerrado antes de terminar. Puedes reintentarlo.';

  @override
  String get rewardedVideoControllerYourAdvertisingPreferencesCouldNotBe =>
      'No hemos podido comprobar sus opciones de privacidad. Vuelva a intentarlo o abra las preferencias de los vídeos.';

  @override
  String get rewardedVideoControllerTheVideoPrivacyFormIsNot =>
      'El formulario de privacidad de vídeos aún no está disponible. Tus créditos gratuitos siguen disponibles.';

  @override
  String get rewardedVideoControllerAdvertisingPreferencesCouldNotBeLoaded =>
      'No se han podido cargar las preferencias publicitarias. Comprueba tu conexión y reinténtalo.';

  @override
  String get rewardedVideoControllerLoadingAdvertisingPreferencesIsTakingToo =>
      'Las preferencias publicitarias tardan demasiado en cargar. Reinténtalo en un momento.';

  @override
  String get rewardedVideoControllerNoVideoIsAvailableRightNow =>
      'No hay vídeos disponibles por ahora. Reinténtalo más tarde.';

  @override
  String get rewardedVideoControllerTheVideoCouldNotBeLoaded =>
      'No se ha podido cargar el vídeo. Comprueba tu conexión.';

  @override
  String get rewardedVideoControllerThisRequestHasExpiredCancelIt =>
      'Esta solicitud ha caducado. Cancélala antes de ver otro vídeo.';

  @override
  String get rewardedVideoControllerTheVideoCouldNotBeLoaded218 =>
      'No se ha podido cargar el vídeo. Reinténtalo más tarde.';

  @override
  String get rewardedVideoControllerTheVideoCouldNotBeShown =>
      'No se ha podido mostrar el vídeo. Puedes reintentarlo.';

  @override
  String get rewardedVideoControllerVideosAreTemporarilyUnavailableYouCan =>
      'Los vídeos no están disponibles temporalmente. Puedes reintentarlo.';

  @override
  String get rewardedVideoControllerYourPreferencesAreCurrentlyUnavailable =>
      'Tus preferencias no están disponibles por ahora.';

  @override
  String get rewardedVideoGatewayVideosAreAvailableOnAndroidAnd =>
      'Los vídeos están disponibles en Android y iOS.';

  @override
  String get rewardedVideoGatewayVideosAreNotYetConfiguredFor =>
      'Los vídeos aún no están configurados para este dispositivo.';

  @override
  String get continuationBalanceCardViewCredits => 'Ver mis créditos';

  @override
  String get continuationBalanceCardRefreshingYourCredits =>
      'Actualizando tus créditos…';

  @override
  String get continuationBalanceCardYourBalanceCannotBeCheckedRight =>
      'No se puede verificar tu saldo por ahora.';

  @override
  String continuationBalanceCardTryAgainInS(Object arg0) {
    return 'Reintentar en $arg0 s';
  }

  @override
  String get continuationBalanceCardRefreshCredits => 'Actualizar créditos';

  @override
  String get continuationBalanceCardNoCreditsAreNeededForYour =>
      'No necesitas créditos para continuar.';

  @override
  String get continuationBalanceCardFreeRemaining => 'Gratis restantes';

  @override
  String get continuationBalanceCardFreeCreditsRemaining =>
      'Créditos gratuitos restantes';

  @override
  String get continuationBalanceCardVideoRemaining => 'De vídeos restantes';

  @override
  String get continuationBalanceCardVideoCreditsRemaining =>
      'Créditos de vídeos restantes';

  @override
  String get continuationBalanceCardVideos => 'Vídeos';

  @override
  String get continuationPageContinueThisMatch => '¿Continuar este match?';

  @override
  String get continuationPageYourCurrentPlanRequiresNoCredit =>
      'Tu plan actual no requiere créditos para tu acuerdo. Cada persona decide por sí misma. La conversación se reanuda tras dos acuerdos válidos.';

  @override
  String get continuationPageYouAcceptAMaximumCostOf =>
      'Aceptas un coste máximo de 1 crédito por tu propio acuerdo. El servidor lo reserva y lo cobra tras dos acuerdos válidos. Cerrar el match después no devuelve un crédito cobrado.';

  @override
  String get continuationPageContinueWithoutCredits => 'Continuar sin créditos';

  @override
  String get continuationPageAcceptUpTo1Credit =>
      'Aceptar 1 crédito como máximo';

  @override
  String get continuationPageRevealYourPhotos => '¿Revelar vuestras fotos?';

  @override
  String get continuationPageYourPhotoMayBecomeVisibleIn =>
      'Tu foto actual será visible en este encuentro cuando ambos aceptéis. Si la cambias, la nueva foto también se compartirá aquí. Puedes retirar tu consentimiento en cualquier momento.';

  @override
  String get continuationPageGiveMyConsent => 'Dar mi consentimiento';

  @override
  String get continuationPageYourMatch => 'Tu match';

  @override
  String get continuationPageYourConversation => 'Tu conversación';

  @override
  String continuationPageYourConversationWith(String firstname) {
    return 'Tu conversación con $firstname';
  }

  @override
  String get continuationPageThisMatchIsNoLongerAvailable =>
      'Este match\nya no está disponible.';

  @override
  String get continuationPageReturnToYourMatchesToCheck =>
      'Vuelve a tus matches para consultar su estado.';

  @override
  String get continuationPageRefreshingMatch => 'Actualizando el match';

  @override
  String get continuationPageTheCostMustBeCheckedAnd =>
      'Es necesario consultar y mostrar de nuevo el coste antes de tu acuerdo.';

  @override
  String get continuationPageYourPhotoRevealRequestStillNeeds =>
      'Tu solicitud para revelar las fotos está pendiente de confirmación.';

  @override
  String get continuationPageResumeTheSamePhotoRevealConsent =>
      'Retomar el mismo acuerdo de revelación';

  @override
  String get continuationPageContinueThisConversation =>
      'Continuar esta conversación';

  @override
  String continuationPageYouCanDecideUntilYouCan(Object arg0) {
    return 'Puedes decidir hasta $arg0. Puedes seguir leyendo vuestros mensajes.';
  }

  @override
  String get continuationPageYourChoiceToContinueHasBeen =>
      'Tu decisión de continuar se ha registrado. La conversación se reanuda cuando se cumplen las condiciones.';

  @override
  String continuationPageThisRequestStillNeedsConfirmationWith(num count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString créditos',
      one: '$countString crédito',
    );
    return 'Esta solicitud está pendiente de confirmación, con un coste máximo aceptado de $_temp0. No se enviará otro acuerdo con un coste distinto.';
  }

  @override
  String get continuationPageResumeTheSameAgreement =>
      'Retomar el mismo acuerdo';

  @override
  String get continuationPageViewMyCredits => 'Ver mis créditos';

  @override
  String get continuationPageEachPersonChoosesIndependentlyTheOther =>
      'Cada persona decide por sí misma. La decisión de la otra persona es privada. Puedes terminar el match desde las opciones de conversación.';

  @override
  String get continuationStringsYourPlanHasChangedCheckYour =>
      'Tu plan ha cambiado. Consulta tus créditos y confirma de nuevo el coste mostrado.';

  @override
  String get continuationStringsNoNewContinuationIsAvailableWithin =>
      'No hay continuaciones disponibles en tu cuota actual.';

  @override
  String get continuationStringsTheDecisionPeriodIsNotOpen =>
      'El periodo de decisión aún no se ha abierto. Actualiza el match.';

  @override
  String get continuationStringsRewardedVideosAreCurrentlyUnavailable =>
      'Los vídeos con recompensa no están disponibles por ahora.';

  @override
  String get continuationStringsNoNewRewardedVideoIsCurrently =>
      'No hay más vídeos con recompensa disponibles para tu cuenta por ahora.';

  @override
  String get continuationStringsYourVideoCreditReserveIsFull =>
      'Tu reserva de créditos de vídeos está llena, incluidas las reservas.';

  @override
  String get continuationStringsThisRewardIsNoLongerAccessible =>
      'Esta recompensa ya no está disponible. Comprueba tus créditos.';

  @override
  String get continuationStringsRewardVerificationIsTemporarilyUnavailableNo =>
      'La verificación de recompensas no está disponible temporalmente. Aún no hay créditos confirmados.';

  @override
  String get creditsBalancePanelYourBalance => 'TU SALDO';

  @override
  String get creditsBalancePanelHistaeFree => 'Histae Gratis';

  @override
  String get creditsBalancePanelTimeToDiscoverEachOther =>
      'Tiempo para descubrirse.';

  @override
  String get creditsBalancePanelNoCreditsAreNeededToContinue =>
      'No necesitas créditos para continuar. Cada persona es libre de seguir con el match.';

  @override
  String availableContinuations(num count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString nuevas continuaciones disponibles',
      one: '$countString nueva continuación disponible',
    );
    return '$_temp0';
  }

  @override
  String get creditsBalancePanelAvailableBalancesExcludingReservedCredits =>
      'Saldos disponibles, sin los créditos reservados.';

  @override
  String get creditsBalancePanelThisWeek => 'Esta semana';

  @override
  String creditsBalancePanelContinuationsConfirmed(Object arg0, Object arg1) {
    return '$arg0 / $arg1 continuaciones confirmadas';
  }

  @override
  String creditsBalancePanelContinuationsConfirmedThisWeekOf(
    Object arg0,
    Object arg1,
  ) {
    return 'Continuaciones confirmadas esta semana: $arg0 de $arg1';
  }

  @override
  String creditsBalancePanelFreeCreditsRenewedOnMondaysAt(Object arg0) {
    return '$arg0 créditos gratuitos renovados los lunes a las 00:00 UTC.';
  }

  @override
  String get creditsBalancePanelNoNewContinuationAvailableRightNow =>
      'No hay continuaciones disponibles por ahora. El saldo tiene en cuenta el límite semanal y las reservas.';

  @override
  String get creditsBalancePanelUnderstandingMyCredits =>
      'Entender mis créditos';

  @override
  String reservedCredits(num count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString créditos reservados',
      one: '$countString crédito reservado',
    );
    return '$_temp0';
  }

  @override
  String get creditsBalancePanelACreditIsReservedWhenYou =>
      'Se reserva un crédito cuando eliges continuar. Se cobra cuando ambos acuerdos están confirmados. Los créditos cobrados no se devuelven al terminar el match.';

  @override
  String creditsBalancePanelVideoReserve(Object arg0, Object arg1) {
    return 'Reserva de vídeos: $arg0 / $arg1';
  }

  @override
  String get creditsBalancePanelVideoCreditsExpireOnMondays =>
      'Los créditos gratuitos se renuevan el lunes a las 00:00 UTC. Los créditos de vídeos no utilizados, incluidos los reservados, caducan al mismo tiempo y deben ganarse de nuevo mediante vídeos. Una reserva gratuita puede seguir vinculada a la semana de tu acuerdo.';

  @override
  String get creditsPageCancelThisRequest => '¿Cancelar esta solicitud?';

  @override
  String get creditsPageCancellationPreventsAnyLaterValidationEven =>
      'La cancelación impide cualquier validación posterior, aunque un vídeo terminado aún se esté verificando.';

  @override
  String get creditsPageCancelRequest => 'Cancelar la solicitud';

  @override
  String get creditsPageYourCredits => 'Tus créditos';

  @override
  String get creditsPageRefreshMyCredits => 'Actualizar mis créditos';

  @override
  String get creditsPageTheNextChapterStartsHere =>
      'El siguiente capítulo\nempieza aquí.';

  @override
  String get creditsPageCreditsForTheConnectionsYouWant =>
      'Créditos para los encuentros que quieres continuar.';

  @override
  String get creditsPageCheckingYourCredits => 'Consultando tus créditos';

  @override
  String get creditsPageYourBalanceStillNeedsChecking =>
      'Tu saldo está pendiente de verificación';

  @override
  String get creditsPageRefreshYourCreditsToViewYour =>
      'Actualiza tus créditos para consultar el saldo.';

  @override
  String get creditsPageAMatchContinuesTogetherEachPerson =>
      'Un match continúa entre dos. Cada persona confirma su propia decisión.';

  @override
  String get partnerPhotoPageThisPhotoIsCurrentlyUnavailable =>
      'Esta foto no está disponible por ahora.';

  @override
  String get partnerPhotoPageLoadingPhoto => 'Cargando la foto';

  @override
  String get partnerPhotoPageYourMatchSPhoto => 'Foto de tu match';

  @override
  String get rewardVideoCardWatchAVideo => 'Ver un vídeo';

  @override
  String get rewardVideoCardChecking => 'Verificando…';

  @override
  String get rewardVideoCardYourPreferences => 'Tus preferencias…';

  @override
  String get rewardVideoCardLoadingVideo => 'Cargando el vídeo…';

  @override
  String get rewardVideoCardVideoPlaying => 'Vídeo en curso…';

  @override
  String get rewardVideoCardAVideoForTheNextChapter =>
      'Un vídeo para\nel siguiente capítulo.';

  @override
  String videoCreditReward(num count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString créditos de continuación',
      one: '$countString crédito de continuación',
    );
    return '+ $_temp0';
  }

  @override
  String get rewardVideoCardIfYouWishWatchAVideo =>
      'Si quieres, mira un vídeo hasta el final para ampliar tu reserva de créditos.';

  @override
  String get rewardVideoCardAlwaysOptionalTheCreditAppearsAfter =>
      'Siempre opcional. El crédito aparece tras validar la recompensa.';

  @override
  String get rewardVideoCardVideoCompletedYourRewardIsBeing =>
      'Vídeo terminado. Tu recompensa se está validando.';

  @override
  String get rewardVideoCardYourRequestIsReadyYouCan =>
      'Tu solicitud está lista. Puedes retomar el vídeo.';

  @override
  String videoRewardConfirmed(num count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString créditos',
      one: '$countString crédito',
    );
    return 'Recompensa validada: $_temp0.';
  }

  @override
  String get rewardVideoCardTheRequestExpiredAVideoCompleted =>
      'La solicitud ha caducado. Un vídeo terminado a tiempo aún puede validarse si la prueba llega antes del reinicio del lunes a las 00:00 UTC.';

  @override
  String get rewardVideoCardThisRequestWasCanceled =>
      'Esta solicitud se ha cancelado.';

  @override
  String get rewardVideoCardCheckReward => 'Verificar la recompensa';

  @override
  String get rewardVideoCardCancelThisRequest => 'Cancelar esta solicitud';

  @override
  String get rewardVideoCardMyAdvertisingChoices =>
      'Mis opciones publicitarias';

  @override
  String get discoveryPageResumingCouldNotBeConfirmedRefresh =>
      'No se ha podido confirmar la reanudación. Actualiza tu visibilidad desde tu perfil.';

  @override
  String get discoveryPageYourProfileCouldNotBeRefreshed =>
      'No se ha podido actualizar tu perfil. Vuelve a tu espacio para retomarlo.';

  @override
  String get discoveryPageUseYourLocation => '¿Usar tu ubicación?';

  @override
  String get discoveryPageHistaeWillTakeAOneOff =>
      'Histae consulta tu ubicación una sola vez para sugerirte perfiles cercanos. Solo se conserva una zona aproximada. No hay seguimiento en segundo plano.';

  @override
  String get discoveryPageLocateThisDevice => 'Localizar este dispositivo';

  @override
  String get discoveryPageBlockThisProfile => '¿Bloquear este perfil?';

  @override
  String get discoveryPageYouWillNoLongerDiscoverOr =>
      'Ya no podréis descubriros ni conversar. Cualquier match existente con esta persona terminará.';

  @override
  String get discoveryPageBlock => 'Bloquear';

  @override
  String get discoveryPageAQuietMomentForNow =>
      'Por ahora, ya ha visto todos los perfiles.';

  @override
  String get discoveryPageJustAMoment => 'Un momento más.';

  @override
  String get discoveryPageYouHaveSeenTheAvailableProfiles =>
      'Ha visto los perfiles disponibles según sus preferencias. Vuelva más tarde.';

  @override
  String get discoveryPageTheSearchCanContinueLoadMore =>
      'La búsqueda puede continuar. Carga más cuando quieras.';

  @override
  String get discoveryPageLoadingDiscovery => 'Cargando descubrimientos';

  @override
  String get discoveryLocationFinding => 'Buscando tu ubicación…';

  @override
  String get discoveryPageSavingYourChoice => 'Enviando su elección…';

  @override
  String get discoveryPagePreparingEncounters =>
      'Descubriendo nuevas personas…';

  @override
  String get discoveryPageOpenYourDeviceSLocationSettings =>
      'Abre los ajustes de ubicación del dispositivo y vuelve a Histae.';

  @override
  String get discoveryPageOpenSettings => 'Abrir ajustes';

  @override
  String get discoveryPageRefreshMyLocation => 'Actualizar mi ubicación';

  @override
  String discoveryPageYourMatchWith(Object arg0) {
    return 'Tu match con $arg0';
  }

  @override
  String get discoveryPageYourPreferences => 'Tus preferencias';

  @override
  String get discoveryPageDiscoveryOptions => 'Opciones de descubrimiento';

  @override
  String get discoveryPageRefreshFeed => 'Actualizar el feed';

  @override
  String get discoveryPageReportThisProfile => 'Denunciar este perfil';

  @override
  String get discoveryPageBlockThisProfile372 => 'Bloquear este perfil';

  @override
  String get discoveryPauseCardPauseMode => 'Modo pausa';

  @override
  String get discoveryPauseCardYourVisibilityStillNeedsCheckingRefresh =>
      'Tu visibilidad está pendiente de verificación. Actualiza su estado antes de cambiar esta opción.';

  @override
  String get discoveryPauseCardYourProfileIsHiddenFromNew =>
      'Tu perfil está oculto en nuevos descubrimientos. Tus matches y conversaciones siguen accesibles.';

  @override
  String get discoveryPauseCardTakeABreakFromNewEncounters =>
      '¿Necesita un respiro? Oculte su perfil y conserve sus conversaciones.';

  @override
  String get discoveryPauseCardCheckingYourVisibility =>
      'Verificando tu visibilidad…';

  @override
  String get discoveryPauseCardYourVisibilityCannotBeCheckedRight =>
      'No se puede verificar tu visibilidad por ahora.';

  @override
  String get discoveryPauseCardRefreshingYourVisibility =>
      'Actualizando tu visibilidad';

  @override
  String get discoveryPauseCardVisibilityCouldNotBeConfirmed =>
      'No se ha podido confirmar la visibilidad.';

  @override
  String discoveryPauseCardTryAgainInS(Object arg0) {
    return 'Reintenta en $arg0 s';
  }

  @override
  String get discoveryPauseCardRefreshMyVisibility =>
      'Actualizar mi visibilidad';

  @override
  String get discoveryStatusSectionsTakeYourTime => 'Tómate tu tiempo.';

  @override
  String get discoveryStatusSectionsALittleAboutYouThenThe =>
      'Un poco de ti.\nDespués, los demás.';

  @override
  String get discoveryStatusSectionsNewEncountersCanWaitYourMatches =>
      'Los nuevos encuentros pueden esperar. Tus matches y conversaciones siguen accesibles.';

  @override
  String get discoveryStatusSectionsCompleteTheseStepsAtYourOwn =>
      'Completa estos pasos a tu ritmo. Tus opciones de privacidad siguen accesibles.';

  @override
  String get discoveryStatusSectionsResumeDiscovery =>
      'Reanudar los descubrimientos';

  @override
  String discoveryStatusSectionsYourChoiceFor(Object arg0) {
    return 'Tu decisión para $arg0';
  }

  @override
  String get discoveryStatusSectionsTheResponseIsUnconfirmedYourChoice =>
      'Su elección sigue aquí, pero no hemos podido comprobar si se recibió. Puede retomar esa misma elección.';

  @override
  String get discoveryStatusSectionsYourRequestIsAwaitingConfirmationNo =>
      'Esperamos la confirmación de su elección antes de continuar.';

  @override
  String get discoveryStringsYourDiscoveryConditionsHaveChangedRefresh =>
      'Tus condiciones de descubrimiento han cambiado. Actualiza los pasos siguientes.';

  @override
  String get discoveryStringsDiscoveryIsTemporarilyUnavailable =>
      'Los descubrimientos no están disponibles temporalmente.';

  @override
  String get discoveryStringsThisPageHasExpiredRefreshProfiles =>
      'Esta página ha caducado. Actualiza los perfiles.';

  @override
  String get discoveryStringsProfilesCannotBeLoadedRightNow =>
      'No se pueden cargar los perfiles por ahora.';

  @override
  String get discoveryStringsAChoiceIsAlreadyRecordedFor =>
      'Ya hay una decisión registrada para este perfil. No se puede modificar.';

  @override
  String get discoveryStringsThisProfileIsNoLongerAvailable =>
      'Este perfil ya no está disponible.';

  @override
  String get discoveryStringsDeviceLocationIsDisabledEnableIt =>
      'La ubicación del dispositivo está desactivada. Actívala en los ajustes y reinténtalo.';

  @override
  String get discoveryStringsLocationAccessWasDeniedYouCan =>
      'Permite el acceso a tu ubicación para actualizarla. Puedes seguir consultando tus conversaciones.';

  @override
  String get discoveryStringsAllowLocationAccessInYourDevice =>
      'Permite el acceso a la ubicación en los ajustes de tu dispositivo para actualizarla. Puedes seguir consultando tus conversaciones.';

  @override
  String get discoveryStringsYourLocationWasNotFoundIn =>
      'No se ha encontrado tu ubicación a tiempo. Reinténtalo en una zona con mejor cobertura.';

  @override
  String get discoveryStringsThisLocationIsTooOldOr =>
      'Esta ubicación es demasiado antigua o no es válida. Solicita otra medición.';

  @override
  String get discoveryStringsYourLocationCannotBeObtainedRight =>
      'No se puede obtener tu ubicación por ahora.';

  @override
  String get discoveryStringsLocationWasInterruptedYouCanRequest =>
      'La localización se ha interrumpido. Puedes solicitarla de nuevo.';

  @override
  String get discoveryStringsYourIntroduction => 'Tu presentación';

  @override
  String get discoveryStringsYourProfileIsPaused => 'Tu perfil está en pausa';

  @override
  String get discoveryStringsYourProfileSSex => 'El sexo de tu perfil';

  @override
  String get discoveryStringsYourDatingPreferences =>
      'Tus preferencias de encuentros';

  @override
  String get discoveryStringsSensitiveData => 'Los datos sensibles';

  @override
  String get discoveryStringsYourLocationChoice => 'Tu elección de ubicación';

  @override
  String get discoveryLocationExpiredTitle => 'Actualiza tu ubicación';

  @override
  String get discoveryLocationExpiredBody =>
      'Así podrás volver a descubrir gente cerca de ti.';

  @override
  String get discoveryLocationUpdateLimited =>
      'Has cambiado de zona hace poco. Espera un poco antes de volver a actualizar tu ubicación.';

  @override
  String get discoveryLocationTitle => 'Tu ubicación';

  @override
  String get discoveryStringsAddYourFirstNameDateOf =>
      'Añade tu nombre, fecha de nacimiento y presentación.';

  @override
  String get discoveryStringsYourProfileIsHiddenFromNew =>
      'Tu perfil está oculto en nuevos descubrimientos. Puedes seguir conversando y retomar los encuentros a tu ritmo.';

  @override
  String get discoveryStringsChooseThePeopleAgesAndDistance =>
      'Elige las personas, edades y distancia que te interesan.';

  @override
  String get discoveryStringsUsingSexAndPreferencesRequiresYour =>
      'El uso del sexo y las preferencias requiere tu consentimiento específico.';

  @override
  String get discoveryStringsDecideWhetherHistaeCanUseYour =>
      'Decide si Histae puede usar tu ubicación para encuentros cercanos.';

  @override
  String get discoveryLocationMissingBody =>
      'Tu ubicación nos permite mostrarte perfiles cercanos.';

  @override
  String get discoveryLocationApproximateFix =>
      'Se ha utilizado tu ubicación aproximada.';

  @override
  String get discoveryLocationUpdateUnconfirmed =>
      'No hemos podido confirmar la actualización de tu ubicación. Comprueba tu conexión e inténtalo de nuevo si hace falta.';

  @override
  String get discoveryStringsThisProfileIsBlockedYouCan =>
      'Este perfil está bloqueado. Ya no podréis descubriros ni conversar.';

  @override
  String get discoveryStringsThisProfileWasRemovedFromDiscovery =>
      'Este perfil se ha retirado de los descubrimientos. No se ha enviado otra decisión.';

  @override
  String get discoveryStringsResumeTheSameLike => 'Retomar el mismo Me gusta';

  @override
  String get discoveryStringsResumeTheSamePass => 'Retomar el mismo pase';

  @override
  String get discoveryStringsResumeBlocking => 'Retomar el bloqueo';

  @override
  String get encounterPageThisMatchIsNoLongerAvailable =>
      'Este match ya no está disponible aquí.';

  @override
  String get encounterPageAMatch => 'Un match';

  @override
  String get encounterPageWordsBroughtYouTogether =>
      'Las palabras\nos han acercado.';

  @override
  String encounterPageYouAndChoseEachOtherA(Object arg0) {
    return '$arg0 y tú os habéis elegido. Se ha creado un match en Histae.';
  }

  @override
  String get encounterPageYourPhotosStayPrivateThisMatch =>
      'Vuestras fotos siguen privadas. Este match no autoriza a revelarlas.';

  @override
  String get encounterPageOpenConversation => 'Abrir la conversación';

  @override
  String get encounterPageBackToDiscovery => 'Volver a los descubrimientos';

  @override
  String get encounterPageBlockThisPerson => '¿Bloquear a esta persona?';

  @override
  String get encounterPageYourMatchWillEndAndYou =>
      'Vuestro match terminará y ya no podréis conversar.';

  @override
  String get encounterPageBlockThisPerson447 => 'Bloquear a esta persona';

  @override
  String get encounterPageReportThisPerson => 'Denunciar a esta persona';

  @override
  String get feedProfileCardReleaseToPass => 'Suelta para pasar';

  @override
  String get feedProfileCardDoubleTapToLikeAtThe =>
      'Toca dos veces para dar Me gusta.\nAl terminar de leer, desliza hacia arriba para pasar.';

  @override
  String get feedProfileCardPass => 'Pasar';

  @override
  String get feedSponsoredCardPass => 'Saltar anuncio';

  @override
  String get feedProfileCardLike => 'Me gusta';

  @override
  String get feedProfileContentAFewTraits => 'Algunos rasgos';

  @override
  String get messageTooLong => 'Tu mensaje supera los 500 caracteres.';

  @override
  String get chatPageEndThisMatch => '¿Terminar este match?';

  @override
  String get chatPageTheMatchWillEndAndYou =>
      'El match terminará y ya no podréis descubriros ni conversar.';

  @override
  String get chatPageTheConversationWillNoLongerBe =>
      'La conversación dejará de estar accesible. Esto no bloquea a la persona. Un crédito cobrado no se devolverá.';

  @override
  String get chatPageEnd => 'Terminar';

  @override
  String get chatPageMatchOptions => 'Opciones del match';

  @override
  String get chatPagePhotosAndContinuation => 'Fotos y continuación';

  @override
  String get chatPageViewTheirProfile => 'Ver su perfil';

  @override
  String get chatPageEndMatch => 'Terminar el match';

  @override
  String get chatPageThisMatchHasEnded => 'Este match\nha terminado.';

  @override
  String get chatPageRefreshTheMatchToOpenThe =>
      'Actualiza el match para abrir la conversación.';

  @override
  String get chatPageTheConversationIsNoLongerAvailable =>
      'La conversación ya no está disponible.';

  @override
  String get chatPageOlderMessages => 'Mensajes anteriores';

  @override
  String get chatPageSent => 'Enviado';

  @override
  String get chatPageResumeReadConfirmation =>
      'Retomar la confirmación de lectura';

  @override
  String get chatPageClosingStillNeedsConfirmationNoNew =>
      'El cierre está pendiente de confirmación. No se enviará ningún mensaje nuevo.';

  @override
  String get chatPageResumeTheSameRequest => 'Retomar la misma solicitud';

  @override
  String get chatPageSending => 'Enviando…';

  @override
  String get chatPageYourMessage => 'Tu mensaje';

  @override
  String get conversationHeaderChooseWhatComesNext => 'Elegir cómo seguir';

  @override
  String get conversationHeaderConversationStatus =>
      'Estado de la conversación';

  @override
  String get conversationHeaderSyncingConversation =>
      'Sincronizando la conversación';

  @override
  String get matchesPageYourMatches => 'Tus matches';

  @override
  String get matchesPageRefreshingMatchesAndCredits =>
      'Actualizando matches y créditos';

  @override
  String get matchesPageThisMatchHasEnded => 'Este match ha terminado.';

  @override
  String get matchesPageViewMoreMatches => 'Ver más matches';

  @override
  String get matchesStringsThisMatchIsNoLongerAvailable =>
      'Este match ya no está disponible.';

  @override
  String get matchesStringsSendingIsUnavailableInThisMatch =>
      'Ahora no puede enviar mensajes. Actualice la conversación para comprobar su estado.';

  @override
  String get matchesStringsWriteANonEmptyMessageOf =>
      'Escribe un mensaje no vacío de hasta 500 caracteres.';

  @override
  String get matchesStringsThisSendRequestNoLongerMatches =>
      'Ya no se puede reenviar este mensaje. Actualice la conversación antes de continuar.';

  @override
  String get matchesStringsThisMessageIsNoLongerAvailable =>
      'Este mensaje ya no está disponible. Actualiza la conversación.';

  @override
  String get matchesStringsThisPageCanNoLongerBe =>
      'Esta página ya no se puede usar. Se actualizará el historial.';

  @override
  String get matchesStringsMatchesAreTemporarilyUnavailableTryAgain =>
      'Los matches no están disponibles temporalmente. Reinténtalo más tarde.';

  @override
  String get matchesStringsTheFirstWords => 'Las primeras palabras';

  @override
  String get matchesStringsSendingPaused => 'Envíos suspendidos';

  @override
  String get matchesStringsConversationOpen => 'Conversación abierta';

  @override
  String get matchesStringsMatchEnded => 'Match terminado';

  @override
  String matchesStringsSendingIsPausedDuringTheContinuation(Object arg0) {
    return 'Los envíos están suspendidos durante la decisión de continuar, hasta $arg0. El historial sigue accesible.';
  }

  @override
  String get matchesStringsYouCanContinueYourConversation =>
      'Puedes continuar la conversación.';

  @override
  String get devicesPageSecureSettingsAreUnavailableActivationRemains =>
      'Los ajustes seguros no están disponibles. La activación sigue pendiente.';

  @override
  String get devicesPageTooManyRequestsWaitBeforeTrying =>
      'Demasiadas solicitudes. Espera antes de reintentarlo.';

  @override
  String get devicesPageTheResponseWasNotConfirmedRefresh =>
      'La respuesta no está confirmada. Actualiza la lista antes de retomar la misma acción.';

  @override
  String get devicesPageDevicesAndNotifications =>
      'Dispositivos y notificaciones';

  @override
  String get devicesPageASignIfYouWish => 'Una señal,\nsi lo deseas.';

  @override
  String get devicesPageChooseToReceiveNotificationsOnThis =>
      'Elige recibir notificaciones en este dispositivo. Las alertas de Histae no contienen el texto privado de tus mensajes.';

  @override
  String get devicesPageOnThisDevice => 'En este dispositivo';

  @override
  String get devicesPagePushNotificationsAreDisabledInThis =>
      'Las notificaciones push están desactivadas hasta configurarlas. Puedes gestionar los dispositivos ya registrados más abajo.';

  @override
  String get devicesPageStoppingNotificationsStillNeedsConfirmation =>
      'La desactivación de las notificaciones está pendiente de confirmación.';

  @override
  String get devicesPageThisDeviceSRegistrationStillNeeds =>
      'El registro de este dispositivo está pendiente de confirmación.';

  @override
  String get devicesPageThisDeviceIsRegisteredForNotifications =>
      'Las notificaciones están activadas aquí. Su recepción también depende de los ajustes de su dispositivo.';

  @override
  String get devicesPageNotificationsAreNotEnabledForThis =>
      'Las notificaciones no están activadas en este dispositivo.';

  @override
  String get devicesPageTheSystemAllowsQuietNotifications =>
      'El sistema permite notificaciones discretas.';

  @override
  String get devicesPageTheSystemDidNotAllowNotifications =>
      'El sistema no ha autorizado las notificaciones. Puedes cambiar el permiso en los ajustes del dispositivo.';

  @override
  String get devicesPageThisDeviceWasRemovedFromYour =>
      'Este dispositivo se ha retirado de tu cuenta. No se registrará de nuevo automáticamente.';

  @override
  String get devicesPageResumeThisRegistration => 'Retomar este registro';

  @override
  String get devicesPageStop => 'Desactivar';

  @override
  String get devicesPageYourRegisteredDevices => 'Tus dispositivos registrados';

  @override
  String get devicesPageThisListIsForNotificationsRemoving =>
      'Esta lista es de notificaciones. Retirar un dispositivo no cierra su sesión; las sesiones se gestionan por separado.';

  @override
  String get devicesPageRefreshingDevices => 'Actualizando dispositivos';

  @override
  String get devicesPageThisRegistrationWasRemovedFromYour =>
      'Este registro se ha retirado de tu cuenta.';

  @override
  String get devicesPageARemovalStillNeedsConfirmationRefresh =>
      'Una retirada está pendiente de confirmación. Actualiza la lista y retoma el mismo dispositivo si sigue presente.';

  @override
  String get devicesPageNoDevicesRegisteredForNotifications =>
      'No hay dispositivos registrados para notificaciones.';

  @override
  String get devicesPageIos => 'iOS';

  @override
  String get devicesPageAndroid => 'Android';

  @override
  String get devicesPageThisDevice => ' · este dispositivo';

  @override
  String devicesPageRegisteredOn(Object arg0) {
    return 'Registrado el $arg0';
  }

  @override
  String devicesPageLastRefreshedOn(Object arg0) {
    return 'Última actualización el $arg0';
  }

  @override
  String get devicesPageRemoveThisDevice => '¿Retirar este dispositivo?';

  @override
  String get devicesPageFutureNotificationsWillNoLongerBe =>
      'No se enviarán más notificaciones a este registro. Su sesión seguirá abierta.';

  @override
  String get devicesPageResumeThisRemoval => 'Retomar esta retirada';

  @override
  String get devicesPageRemoveThisDevice573 => 'Retirar este dispositivo';

  @override
  String get devicesPageRefreshDevices => 'Actualizar dispositivos';

  @override
  String get privacyDetailPageMySessions => 'Mis sesiones';

  @override
  String get privacyDetailPageBlockedPeople => 'Personas bloqueadas';

  @override
  String get privacyDetailPageMyDataRequests => 'Mis solicitudes de datos';

  @override
  String get privacyDetailPageExportMyData => 'Exportar mis datos';

  @override
  String get privacyDetailPageDeleteMyAccount => 'Eliminar mi cuenta';

  @override
  String get privacyDetailPageOperationInProgress => 'Operación en curso';

  @override
  String get privacyDetailPageClosingASessionRemovesItsAccess =>
      'Cerrar una sesión retira su acceso a tu cuenta. Las fechas usan la hora local de este dispositivo.';

  @override
  String get privacyDetailPageARevocationStillNeedsConfirmationRefresh =>
      'Una revocación está pendiente de confirmación. Actualiza la lista y retoma la misma sesión si sigue presente.';

  @override
  String get privacyDetailPageThisDevice => 'Este dispositivo';

  @override
  String get privacyDetailPageOtherSession => 'Otra sesión';

  @override
  String privacyDetailPageCreatedOn(Object arg0) {
    return 'Creada el $arg0';
  }

  @override
  String privacyDetailPageLastRenewedOn(Object arg0) {
    return 'Última renovación el $arg0';
  }

  @override
  String privacyDetailPageExpiresOn(Object arg0) {
    return 'Caduca el $arg0';
  }

  @override
  String get privacyDetailPageCloseThisSession => '¿Cerrar esta sesión?';

  @override
  String get privacyDetailPageYouWillBeSignedOutOn =>
      'Se cerrará tu sesión en este dispositivo.';

  @override
  String get privacyDetailPageThisAccessWillBeRevokedThe =>
      'Este acceso se revocará. El dispositivo deberá volver a iniciar sesión.';

  @override
  String get privacyDetailPageResumeRevocation => 'Retomar la revocación';

  @override
  String get privacyDetailPageCloseThisSession594 => 'Cerrar esta sesión';

  @override
  String get privacyDetailPageNoSessionsLoaded => 'No hay sesiones cargadas.';

  @override
  String get privacyDetailPageRefreshSessions => 'Actualizar sesiones';

  @override
  String get privacyDetailPageLoadMore => 'Cargar más';

  @override
  String get privacyDetailPageCloseAllSessions => '¿Cerrar todas las sesiones?';

  @override
  String get privacyDetailPageYouWillAlsoBeSignedOut =>
      'También se cerrará tu sesión en este dispositivo.';

  @override
  String get privacyDetailPageCloseAll => 'Cerrar todo';

  @override
  String get privacyDetailPageCloseAllMySessions => 'Cerrar todas mis sesiones';

  @override
  String get privacyDetailPageUnblockingSomeoneDoesNotRestoreAny =>
      'Desbloquear a alguien no restaura matches ni conversaciones anteriores.';

  @override
  String get privacyDetailPageUnblockingStillNeedsConfirmationRefreshBefore =>
      'El desbloqueo está pendiente de confirmación. Actualiza antes de retomar la misma solicitud.';

  @override
  String get privacyDetailPageBlockedProfile => 'Perfil bloqueado';

  @override
  String privacyDetailPageBlockedOn(Object arg0) {
    return 'Bloqueado el $arg0';
  }

  @override
  String get privacyDetailPageUnblockThisPerson =>
      '¿Desbloquear a esta persona?';

  @override
  String get privacyDetailPageYouMayDiscoverEachOtherAgain =>
      'Podréis descubriros de nuevo según vuestras preferencias. Los mensajes anteriores seguirán cerrados.';

  @override
  String get privacyDetailPageUnblock => 'Desbloquear';

  @override
  String get privacyDetailPageResumeUnblocking => 'Retomar el desbloqueo';

  @override
  String get privacyDetailPageNoBlockedPeopleInThisList =>
      'No hay personas bloqueadas en esta lista.';

  @override
  String get privacyDetailPageRefreshBlocks => 'Actualizar bloqueos';

  @override
  String get privacyDetailPageTheseRequestsAreSubmittedForProcessing =>
      'Si no puedes corregir un dato en «Mi perfil», describe el cambio que solicitas. La exportación de datos y la eliminación de la cuenta siguen disponibles en sus apartados.';

  @override
  String get privacyDetailPageTheResponseStillNeedsConfirmationRefresh =>
      'La respuesta está pendiente de confirmación. Actualiza el seguimiento antes de retomar este mismo trámite.';

  @override
  String get privacyDetailPageSubmitThisRequest => '¿Enviar esta solicitud?';

  @override
  String privacyDetailPageThisRequestWillBeRecordedFor(Object arg0) {
    return '$arg0: se registrará este trámite para su gestión. Podrás consultar su estado en el seguimiento.';
  }

  @override
  String get privacyDetailPageSubmitMyRequest => 'Enviar mi solicitud';

  @override
  String get privacyDetailPageResumeThisRequest => 'Retomar esta solicitud';

  @override
  String get privacyDetailPageTrackYourRequests =>
      'Seguimiento de tus solicitudes';

  @override
  String privacyDetailPageCompletedOn(Object arg0) {
    return '\nTerminada el $arg0';
  }

  @override
  String get privacyDetailPageNoRequestsToTrack =>
      'No hay solicitudes en tu seguimiento.';

  @override
  String get privacyDetailPageRefreshTracking => 'Actualizar seguimiento';

  @override
  String get privacyDetailPageYourDataWithinReach => 'Tus datos,\na mano.';

  @override
  String get privacyDetailPageYourExportContainsPersonalInformationIt =>
      'Tu exportación contiene información personal. Se descarga en un espacio temporal privado. Después eliges dónde compartirla.';

  @override
  String get privacyDetailPagePreparationMayTakeAFewMinutes =>
      'La preparación puede tardar unos minutos. El archivo temporal se limpia al salir o en segundo plano. Durante el uso compartido, se conserva hasta que vuelvas a Histae. Las copias guardadas por el destino dependen de este.';

  @override
  String get privacyDetailPageDownloadMyExport => 'Descargar mi exportación';

  @override
  String get privacyDetailPageDownloadAgain => 'Descargar de nuevo';

  @override
  String get privacyDetailPageShareYourExport => '¿Compartir tu exportación?';

  @override
  String get privacyDetailPageChooseATrustedDestinationForThis =>
      'Elige un destino de confianza para este archivo personal.';

  @override
  String get privacyDetailPageChooseADestination => 'Elegir un destino';

  @override
  String get privacyDetailPageMyHistaeExport => 'Mi exportación Histae';

  @override
  String get privacyDetailPageChooseWhereToShareTheFile =>
      'Elegir dónde compartir el archivo';

  @override
  String get privacyDetailPageEraseTemporaryFile =>
      'Borrar el archivo temporal';

  @override
  String get privacyDetailPageCloseThisChapter => 'Cerrar este\ncapítulo.';

  @override
  String get privacyDetailPageDeletionClosesYourAccountAndSessions =>
      'La eliminación cierra tu cuenta y tus sesiones. Tus matches y conversaciones dejan de ser accesibles. Esta acción es irreversible.';

  @override
  String get privacyDetailPageOnceAcceptedYourDataContinuesTo =>
      'Una vez aceptada la solicitud, la limpieza de datos continúa en segundo plano. Puedes exportarlos antes de continuar. Si se pierde la respuesta, la app cierra la sesión local sin anunciar una eliminación confirmada.';

  @override
  String get privacyDetailPageTypeDeleteToConfirm =>
      'Escribe ELIMINAR para confirmar';

  @override
  String get privacyDetailPagePermanentlyDeleteYourAccount =>
      '¿Eliminar tu cuenta definitivamente?';

  @override
  String get privacyDetailPageYourAccountClosesAsSoonAs =>
      'Tu cuenta se cerrará al aceptar la solicitud. La limpieza continuará en segundo plano.';

  @override
  String get privacyDetailPageRequestInProgress => 'Solicitud en curso…';

  @override
  String get privacyDetailPagePermanentlyDeleteMyAccount =>
      'Eliminar mi cuenta definitivamente';

  @override
  String get privacyHubPageYourAdvertisingPreferencesAreCurrentlyUnavailable =>
      'Tus preferencias publicitarias no están disponibles por ahora.';

  @override
  String get privacyHubPagePrivacyAndSecurity => 'Privacidad y seguridad';

  @override
  String get privacyHubPageWithConfidence => 'Con toda\nconfianza.';

  @override
  String get privacyHubPageFindYourChoicesAccessAndData =>
      'Consulta tus opciones, accesos y datos.';

  @override
  String get privacyHubPageMyConsents => 'Mis consentimientos';

  @override
  String get privacyHubPageViewOrChangeMyChoices =>
      'Consultar o modificar mis opciones';

  @override
  String get privacyHubPageViewAndRevokeAccess => 'Consultar y revocar accesos';

  @override
  String get privacyHubPageReviewMyVideoPreferences =>
      'Revisar mis preferencias de anuncios';

  @override
  String get privacyHubPageChooseAlertsAndManageDevices =>
      'Elegir alertas y gestionar dispositivos';

  @override
  String get privacyHubPageManageBlocks => 'Gestionar bloqueos';

  @override
  String get privacyHubPageExerciseMyRightsAndTrackRequests =>
      'Ejercer mis derechos y seguir mis solicitudes';

  @override
  String get privacyHubPageDownloadThenChooseWhereToShare =>
      'Descargar y elegir dónde compartir';

  @override
  String get privacyHubPageCloseMyAccountAndRequestCleanup =>
      'Cerrar mi cuenta y solicitar su limpieza';

  @override
  String get privacyStringsAccessToMyData => 'Consultar mis datos';

  @override
  String get privacyStringsErasureRequest =>
      'Solicitar la supresión de mis datos';

  @override
  String get privacyStringsPortability =>
      'Reutilizar mis datos en otro servicio';

  @override
  String get privacyStringsRestrictionOfProcessing =>
      'Limitar el uso de mis datos';

  @override
  String get privacyStringsObjectionToProcessing =>
      'Oponerme a determinados usos';

  @override
  String get privacyStringsReceived => 'Recibida';

  @override
  String get privacyStringsInProgress => 'En curso';

  @override
  String get privacyStringsCompleted => 'Terminada';

  @override
  String get privacyStringsRejected => 'Rechazada';

  @override
  String get privacyStringsInappropriateContent => 'Contenido inapropiado';

  @override
  String get privacyStringsFakeProfile => 'Perfil falso';

  @override
  String get privacyStringsHarassment => 'Acoso';

  @override
  String get privacyStringsOtherReason => 'Otro motivo';

  @override
  String get privacyStringsThisPersonIsUnblockedPreviousMatches =>
      'Esta persona está desbloqueada. No se restauran los matches anteriores.';

  @override
  String get privacyStringsARequestOfThisTypeIs =>
      'Ya hay una solicitud de este tipo abierta. Puedes seguirla más abajo.';

  @override
  String get privacyStringsYourRequestWasReceivedProcessingWill =>
      'Tu solicitud se ha recibido. Podrás seguir su tramitación aquí.';

  @override
  String get privacyStringsYourExportIsReadyOnThis =>
      'Tu exportación está lista en este dispositivo. Puedes elegir dónde compartirla.';

  @override
  String get privacyStringsTheShareSheetIsClosedThis =>
      'Se ha cerrado la ventana de compartir. Esto no confirma la recepción del archivo.';

  @override
  String get privacyStringsTemporaryFileCleanupFailedTryErasing =>
      'No se ha podido limpiar el archivo temporal. Intenta borrarlo de nuevo.';

  @override
  String get privacyStringsSharingCouldNotBeOpenedDownload =>
      'No se ha podido abrir el uso compartido. Descarga la exportación de nuevo para reintentarlo.';

  @override
  String get privacyStringsTheFileCouldNotBeSaved =>
      'No se ha podido guardar el archivo. Comprueba el espacio disponible.';

  @override
  String get privacyStringsYourExportExceedsTheAllowedSize =>
      'Tu exportación supera el tamaño permitido. Puedes solicitar acceso a tus datos.';

  @override
  String get privacyStringsARequestOfThisTypeIs692 =>
      'Ya hay una solicitud de este tipo abierta.';

  @override
  String get privacyStringsAReportAboutThisPersonIs =>
      'Ya hay una denuncia sobre esta persona pendiente de revisión.';

  @override
  String get privacyStringsConfirmationExpiredRestartDeletionIfYou =>
      'La confirmación ha caducado. Reinicia la eliminación si quieres.';

  @override
  String get privacyStringsTheOperationWasInterrupted =>
      'La operación se ha interrumpido.';

  @override
  String get privacyStringsTheResponseCouldNotBeConfirmed =>
      'No se ha podido confirmar la respuesta. Actualiza el seguimiento antes de retomar la misma solicitud.';

  @override
  String get privacyStringsYourDeletionRequestWasAcceptedYour =>
      'Tu solicitud de eliminación se ha aceptado. Tu cuenta ya no es accesible; la limpieza de datos continúa en segundo plano.';

  @override
  String get privacyStringsNoDeletionResponseWasReceivedThe =>
      'No se ha recibido respuesta a la eliminación. Falta confirmar la aceptación de la solicitud.';

  @override
  String get privacyStringsAccountDeletionWasNotAcceptedThis =>
      'La eliminación de la cuenta no se ha aceptado. Inicia sesión de nuevo si quieres volver a intentarlo.';

  @override
  String get reportPageReportAProfile => 'Denunciar un perfil';

  @override
  String get reportPageASpaceToFeelAtEase => 'Un espacio\npara sentirse bien.';

  @override
  String get reportPageYourReportWillBeReviewedBlocking =>
      'Tu denuncia se enviará para su revisión. Bloquear es una decisión independiente disponible después del envío.';

  @override
  String get reportPageABriefAccountOfWhatHappened =>
      'Basta un breve relato de los hechos.';

  @override
  String get reportPageTheResponseIsUnconfirmedOnlyThis =>
      'La respuesta no está confirmada. Solo se podrá reenviar la misma denuncia. Volver atrás descarta el borrador local sin cancelar un posible envío.';

  @override
  String get reportPageResumeThisReport => 'Retomar esta denuncia';

  @override
  String get reportPageSubmitReport => 'Enviar la denuncia';

  @override
  String get reportPageYourReportWasReceivedThankYou =>
      'Tu denuncia se ha recibido. Gracias por avisarnos.';

  @override
  String get reportPageConversationsWillEndPreviousMatchesWill =>
      'Las conversaciones terminarán. Los matches anteriores no se restaurarán tras desbloquear.';

  @override
  String get reportPageAlsoBlockThisPerson => 'Bloquear también a esta persona';

  @override
  String get underage => 'Histae está reservado a mayores de 18 años.';

  @override
  String get firstnameInvalid => 'El nombre es obligatorio (máximo 100 bytes).';

  @override
  String get sexInvalid => 'Elige uno de los valores disponibles.';

  @override
  String get bioTooLong => 'Tu presentación es demasiado larga.';

  @override
  String get bioRequired => 'Escribe unas palabras para presentarte.';

  @override
  String get ageRangeInvalid =>
      'Las edades deben ir de 18 a 99 años, en ese orden.';

  @override
  String get distanceInvalid => 'La distancia debe estar entre 1 y 500 km.';

  @override
  String get answerInvalid =>
      'Cada respuesta debe tener de 10 a 300 caracteres en una línea (máximo 1000 bytes).';

  @override
  String get answersEditorYourAnswers => 'Tus respuestas';

  @override
  String get answersEditorThreeQuestionsAThousandWaysTo =>
      'Tres preguntas.\nMil formas de ser tú.';

  @override
  String get answersEditorChooseWhatYouWantToShare =>
      'Elige lo que quieres contar. También decides el orden de tus respuestas.';

  @override
  String get answersEditorYourSelection => 'Tu selección';

  @override
  String answersEditor3Answers(Object arg0) {
    return '$arg0 / 3 respuestas';
  }

  @override
  String get answersEditorYourFirstWord => 'Tu primera palabra.';

  @override
  String get answersEditorAHabitAWishALittle =>
      'Una costumbre, un deseo, algo pequeño que te hace feliz. Empieza con una pregunta.';

  @override
  String answersEditorAnswer737(Object arg0) {
    return 'Respuesta $arg0';
  }

  @override
  String get answersEditor10To300Characters => 'De 10 a 300 caracteres';

  @override
  String get answersEditorThisQuestionIsNoLongerIn =>
      'Esta pregunta ya no está en el catálogo. Retírala para guardar otra selección.';

  @override
  String answersEditorMoveAnswerUp(Object arg0) {
    return 'Subir la respuesta $arg0';
  }

  @override
  String answersEditorMoveAnswerDown(Object arg0) {
    return 'Bajar la respuesta $arg0';
  }

  @override
  String get answersEditorAddAQuestion => 'Añadir una pregunta';

  @override
  String get answersEditorYourSelectionIsCompleteRemoveA =>
      'Tu selección está completa. Retira una pregunta para elegir otra.';

  @override
  String get answersEditorYourAnswersWillAppearOnYour =>
      'Tus respuestas se verán en tu perfil tras aprobarse. Evita datos de contacto.';

  @override
  String get answersEditorSaveMyAnswers => 'Guardar mis respuestas';

  @override
  String get answersEditorRemoveTheUnavailableQuestionBeforeSaving =>
      'Retira la pregunta no disponible antes de guardar.';

  @override
  String get answersEditorEraseAllYourAnswers =>
      '¿Borrar todas tus respuestas?';

  @override
  String get answersEditorSaveThisSelection => '¿Guardar esta selección?';

  @override
  String get answersEditorThisSelectionWillReplaceAllYour =>
      'Esta selección sustituirá todas tus respuestas actuales, en este orden.';

  @override
  String get answersEditorEraseAll => 'Borrar todo';

  @override
  String get answersEditorSave => 'Guardar';

  @override
  String get identityEditorYourOwnWay => 'A tu manera.';

  @override
  String get identityEditorEverydayDetailsOftenMakeTheBest =>
      'Los detalles cotidianos suelen crear las mejores conversaciones.';

  @override
  String get identityEditorFirstName => 'Nombre';

  @override
  String get identityEditorDateOfBirth => 'Fecha de nacimiento';

  @override
  String get identityEditorSex => 'Sexo';

  @override
  String get identityEditorSexIsOptionalWhenSavingThis =>
      'El sexo es opcional para guardar el perfil. Su uso requiere tu consentimiento para datos sensibles, disponible en tus opciones de privacidad.';

  @override
  String get identityEditorAFewWordsAboutYou => 'Unas palabras sobre ti';

  @override
  String get photoPageSelectionWasInterruptedChooseYourPhoto =>
      'La selección se ha interrumpido. Elige de nuevo tu foto para esta cuenta.';

  @override
  String get photoPageTheTemporaryPreviewIsUnavailableRefresh =>
      'La vista previa temporal no está disponible. Actualiza para obtener otro enlace.';

  @override
  String get photoPageChangeSelection => '¿Cambiar la selección?';

  @override
  String get photoPageTheSavedPhotoRequestWillBe =>
      'La solicitud de foto guardada se descartará.';

  @override
  String get photoPageChooseAnotherPhoto => 'Elegir otra foto';

  @override
  String get photoPageYourPhoto => 'Tu foto';

  @override
  String get photoPageAFaceAtTheRightTime => 'Un rostro,\nen su momento.';

  @override
  String get photoPageOnePersonalPhotoItDoesNot =>
      'Necesitas una foto para acceder al feed. Será privada hasta que ambos aceptéis revelarla en cada encuentro. Si la cambias, la nueva foto se utilizará en los encuentros que ya hayas autorizado.';

  @override
  String get photoPageYourCurrentPhoto => 'Tu foto actual';

  @override
  String get photoPageYourSelectionNotYetConfirmedBy =>
      'Vista previa de tu nueva foto, aún sin guardar';

  @override
  String get photoPagePreviewUnavailable => 'Vista previa no disponible';

  @override
  String get photoPagePreparingOrLoadingPhoto =>
      'Preparando o cargando la foto';

  @override
  String get photoPageTheUploadMayHaveSucceededResuming =>
      'El envío puede haber tenido éxito. Al retomarlo se conservan la misma foto y solicitud. No hay reenvío automático.';

  @override
  String get photoPageChooseAPhoto => 'Elegir una foto';

  @override
  String get photoPageRefreshPhoto => 'Actualizar la foto';

  @override
  String get photoPageRemoveYourPhoto => '¿Retirar tu foto?';

  @override
  String get photoPageThePhotoWillNoLongerBe =>
      'La foto dejará de estar disponible. La limpieza del almacenamiento continuará en segundo plano.';

  @override
  String get photoPageRemovePhoto => 'Retirar la foto';

  @override
  String get photoPageRemoveMyPhoto => 'Retirar mi foto';

  @override
  String get preferencesChoose => 'Elegir';

  @override
  String get preferencesEditorIWantToMeet => 'Quiero conocer';

  @override
  String get preferencesEditorMinimumAge => 'Edad mínima';

  @override
  String get preferencesEditorMaximumAge => 'Edad máxima';

  @override
  String get preferencesEditorMaximumDistanceKm => 'Distancia máxima';

  @override
  String get profileEditorLeaveWithoutSaving => '¿Salir sin guardar?';

  @override
  String get profileEditorYourDraftWillBeDiscarded =>
      'No se guardarán las palabras que acaba de escribir.';

  @override
  String get profileEditorLeave => 'Salir';

  @override
  String get profileEditorSavingOrRefreshing => 'Guardando o actualizando';

  @override
  String get profileEditorTheResultIsUncertainRefreshThe =>
      'No hemos podido comprobar si se guardaron los cambios. Sus palabras siguen aquí. Actualice antes de volver a intentarlo.';

  @override
  String get profileEditorRefreshServerData =>
      'Comprobar los cambios guardados';

  @override
  String get profileFeedPreviewPageMyProfileInTheFeed => 'Mi perfil en el feed';

  @override
  String get profileFeedPreviewPageTheseAreThePartsOfYour =>
      'Estos son los elementos de tu perfil que ven los demás. Tu foto no aparece en el feed.';

  @override
  String get profileFeedPreviewPageRefreshingYourPreview =>
      'Actualizando tu vista previa';

  @override
  String get profileFeedPreviewPageYourPreviewCannotBeShownReturn =>
      'No se puede mostrar tu vista previa. Vuelve al perfil para completarlo o actualiza tus datos.';

  @override
  String get profileFeedPreviewPageDistanceDependsOnTheViewer =>
      'Distancia según la persona';

  @override
  String get profilePageAMeetingStartsWithYou =>
      'Un encuentro\nempieza por ti.';

  @override
  String profilePageTheWordsOf(Object arg0) {
    return '$arg0, sin más.';
  }

  @override
  String get profilePageAWayToTellYourStory =>
      'Un recuerdo, un deseo, una pequeña alegría. Dé un punto de partida a la conversación.';

  @override
  String get profilePagePreviewMyProfile => 'Vista previa de mi perfil';

  @override
  String get profilePageLoadingProfile => 'Cargando el perfil';

  @override
  String get profilePageSavingIsUncertainRefreshTheData =>
      'No hemos podido comprobar si se guardaron los cambios. Actualice su perfil antes de volver a intentarlo; puede retomar el envío de la misma foto.';

  @override
  String get profilePageTheDetailsThatMatter => 'Los detalles que importan.';

  @override
  String get profilePageYourAccount => 'Mis ajustes';

  @override
  String get profilePageMyContinuationCredits => 'Mis créditos';

  @override
  String get profilePanelsYourAnswersCouldNotBeRefreshed =>
      'No se han podido consultar tus respuestas. Actualiza el perfil para recuperarlas.';

  @override
  String get profilePanelsLittleDetailsMakeGreatConversations =>
      'Un domingo perfecto, una canción en bucle, una pasión inesperada…';

  @override
  String get profilePanelsChooseUpToThreeQuestionsTo =>
      'Elija hasta tres preguntas. No hace falta una respuesta perfecta, solo la suya.';

  @override
  String get profileSectionsCreateMyProfile => 'Crear mi perfil';

  @override
  String get profileSectionsEditMyIntroduction => 'Editar mi presentación';

  @override
  String get profileSectionsYourIntroductionCouldNotBeRefreshed =>
      'No se ha podido consultar tu presentación.';

  @override
  String get profileSectionsBooksYouLovePlacesYouFeel =>
      'Lo que le hace reír, lo que le apasiona, lo que le gustaría compartir… Bastan unas palabras para empezar.';

  @override
  String get profileSectionsConversationStarters => 'Inicios de conversación';

  @override
  String get profileSectionsRefreshNeeded => 'Por actualizar';

  @override
  String get profileSectionsWriteMyAnswers => 'Escribir mis respuestas';

  @override
  String get profileSectionsYourPreferencesCouldNotBeRefreshed =>
      'No se han podido consultar tus preferencias.';

  @override
  String get profileSectionsThePeopleAgesAndDistanceThat =>
      'Las personas, edades y distancia que te interesan.';

  @override
  String get profileSectionsEditMyPreferences => 'Editar mis preferencias';

  @override
  String get profileSectionsChooseMyConsents => 'Elegir mis consentimientos';

  @override
  String get profileSectionsWhatMakesYouYou => 'Lo que te define';

  @override
  String get profileSectionsYourTraitsCouldNotBeRefreshed =>
      'No se han podido consultar tus rasgos.';

  @override
  String get profileSectionsAFewTraitsToShowYour =>
      'Algunos rasgos para mostrar tu personalidad.';

  @override
  String get profileSectionsTheTraitsYouChoseToTell =>
      'Sus pequeños toques personales.';

  @override
  String get profileSectionsChooseMyTraits => 'Elegir mis rasgos';

  @override
  String get profileSectionsAPhotoForLater => 'Una foto, para más tarde';

  @override
  String get profilePhotoLoadFailed => 'No se ha podido cargar tu foto.';

  @override
  String get profileSectionsOnePhotoRevealedAfterMutualConsent =>
      'Una sola foto, revelada tras un acuerdo mutuo.';

  @override
  String get profileSectionsManageMyPhoto => 'Gestionar mi foto';

  @override
  String get profileStringsCheckYourFirstNameDateOf =>
      'Revisa el nombre, la fecha de nacimiento, el sexo y la presentación.';

  @override
  String get profileStringsCheckAllFourPreferencesAndTheir =>
      'Revisa las cuatro preferencias y sus límites.';

  @override
  String get profileStringsCheckYourAnswersUpToThree =>
      'Revisa tus respuestas: hasta tres preguntas distintas, de 10 a 300 caracteres cada una.';

  @override
  String get profileStringsAQuestionIsNoLongerAvailable =>
      'Una pregunta ya no está disponible. Consulta el catálogo antes de cambiar tu selección; el borrador sigue visible.';

  @override
  String get profileStringsThisTraitIsNoLongerAvailable =>
      'Este rasgo ya no está disponible. Actualiza los rasgos.';

  @override
  String get profileStringsCreateYourProfileFirst => 'Crea primero tu perfil.';

  @override
  String get profileStringsThePhotoCouldNotBePrepared =>
      'No se ha podido preparar la foto. Comprueba los permisos de la cámara o de la fototeca en los ajustes, o elige otra imagen.';

  @override
  String get profileStringsThisPhotoIsNotRecognizedChoose =>
      'No se reconoce esta foto. Elige otra imagen.';

  @override
  String get profileStringsThePreparedPhotoMustBeNo =>
      'La foto preparada debe ocupar como máximo 500 000 bytes.';

  @override
  String get profileStringsPhotosAreTemporarilyUnavailable =>
      'Las fotos no están disponibles temporalmente.';

  @override
  String get profileStringsAPhotoUpdateIsInProgress =>
      'Hay una actualización de foto en curso. Consulta el perfil y retoma la misma solicitud.';

  @override
  String get profileStringsThisPhotoRequestCanNoLonger =>
      'Ya no se puede retomar esta solicitud de foto. Consulta el perfil antes de elegir otra.';

  @override
  String get profileStringsUnderReview => 'En revisión';

  @override
  String get profileStringsApproved => 'Aprobado';

  @override
  String get profileStringsNeedsEditing => 'Por modificar';

  @override
  String get profileStringsRepetitiveOrPromotionalContent =>
      'contenido repetitivo o promocional';

  @override
  String get profileStringsInsultingLanguage => 'lenguaje insultante';

  @override
  String get profileStringsPersonalContactDetails =>
      'datos de contacto personales';

  @override
  String get profileStringsExplicitContent => 'contenido explícito';

  @override
  String get profileStringsContentNeedsRechecking =>
      'contenido por revisar de nuevo';

  @override
  String get profileStringsReviewNeeded => 'revisión necesaria';

  @override
  String get profileStringsNotProvided => 'Sin indicar';

  @override
  String get profileStringsWomen => 'Mujeres';

  @override
  String get profileStringsMen => 'Hombres';

  @override
  String get profileStringsWomenAndMen => 'Mujeres y hombres';

  @override
  String get questionPickerChooseAQuestion => 'Elegir una pregunta';

  @override
  String get questionPickerCloseQuestions => 'Cerrar preguntas';

  @override
  String get questionPickerSearch => 'Buscar';

  @override
  String get questionPickerNoOtherQuestionsAreCurrentlyAvailable =>
      'No hay más preguntas disponibles por ahora.';

  @override
  String get questionPickerNoQuestionsMatchYourSearch =>
      'Ninguna pregunta coincide con tu búsqueda.';

  @override
  String get traitsEditorYourTraits => 'Tus rasgos';

  @override
  String get traitsEditorWhatMakesYouYouEachChoice =>
      'Lo que te define. Cada elección se guarda al instante.';

  @override
  String get traitsEditorNoTraitsAreCurrentlyAvailable =>
      'No hay rasgos disponibles por ahora.';

  @override
  String get appStringsRefresh => 'Actualizar';

  @override
  String get appStringsMessaging => 'Mensajería';

  @override
  String get consentStringsLocation => 'Ubicación';

  @override
  String get creditsBalancePanelFree => 'Gratuitos';

  @override
  String get creditsPageKeep => 'Conservar';

  @override
  String get messageEmpty => 'Escribe unas palabras antes de enviar.';

  @override
  String get chatPageSend => 'Enviar';

  @override
  String get conversationHeaderClose => 'Cerrar';

  @override
  String get matchPreviewCardYou => 'Tú: ';

  @override
  String get devicesPageRemove => 'Retirar';

  @override
  String get reportTooLong =>
      'Tu descripción es demasiado larga. Acórtala antes de enviarla.';

  @override
  String get privacyDetailPageSubmit => 'Enviar';

  @override
  String get privacyDetailPageDelete => 'ELIMINAR';

  @override
  String get privacyStringsRectification =>
      'Corregir datos que no puedo editar';

  @override
  String get privacyStringsSpam => 'Spam';

  @override
  String get reportPageReason => 'Motivo';

  @override
  String get reportPageDescriptionOptional => 'Descripción (opcional)';

  @override
  String get birthdateInvalid =>
      'Indica una fecha válida con el formato AAAA-MM-DD.';

  @override
  String get peopleRequired => 'Elige las personas que deseas conocer.';

  @override
  String profileSectionsAgesKm(
    Object arg0,
    Object arg1,
    Object arg2,
    Object arg3,
  ) {
    return '$arg0 · $arg1–$arg2 años · $arg3 km';
  }

  @override
  String get profileStringsWoman => 'Mujer';

  @override
  String get profileStringsMan => 'Hombre';

  @override
  String get profileStringsOther => 'Otro';

  @override
  String continuationBalanceCard(Object arg0, Object arg1) {
    return '$arg0: $arg1';
  }

  @override
  String encounterPage(Object arg0, Object arg1) {
    return '$arg0, $arg1';
  }

  @override
  String matchPreviewCard(Object arg0, Object arg1) {
    return '$arg0$arg1';
  }

  @override
  String unreadMessages(num count) {
    final intl.NumberFormat countNumberFormat =
        intl.NumberFormat.decimalPattern(localeName);
    final String countString = countNumberFormat.format(count);

    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$countString mensajes sin leer',
      one: '$countString mensaje sin leer',
    );
    return '$_temp0';
  }

  @override
  String answersEditor300(Object arg0) {
    return '$arg0 / 300';
  }

  @override
  String profilePanels(Object arg0, Object arg1) {
    return '$arg0  /  $arg1';
  }

  @override
  String priceMonthly(String price) {
    return '$price / mes';
  }

  @override
  String priceAnnual(String price) {
    return '$price / año';
  }

  @override
  String discoveryApproximateDistance(String distance) {
    return 'En un radio de unos $distance km';
  }

  @override
  String matchCreatedOn(String date) {
    return 'Match creado el $date.';
  }

  @override
  String chooseOffer(String name) {
    return 'Elegir $name';
  }

  @override
  String appVersion(String version) {
    return 'Versión $version';
  }

  @override
  String creditsAvailable(num count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'continuaciones disponibles',
      one: 'continuación disponible',
    );
    return '$_temp0';
  }

  @override
  String get languageTitle => 'Idioma';

  @override
  String get languageSystem => 'Idioma del dispositivo';

  @override
  String get languageFrench => 'Français';

  @override
  String get languageEnglish => 'English';

  @override
  String get languageSpanish => 'Español';

  @override
  String get languageItalian => 'Italiano';

  @override
  String get languageSaveFailure =>
      'No se ha podido guardar el idioma. Reinténtalo.';

  @override
  String get languageSaving => 'Guardando el idioma…';

  @override
  String get languageDescription =>
      'El idioma elegido se aplica a la interfaz, los catálogos y las notificaciones de este dispositivo. Si lo eliges con la sesión iniciada, también actualiza la preferencia de la cuenta. Los mensajes, biografías y respuestas de las personas conservan su idioma original.';

  @override
  String get iosLocationPermission =>
      'Histae usa una ubicación puntual para proponer encuentros cercanos. Tu ubicación exacta permanece privada, sin seguimiento en segundo plano.';

  @override
  String get iosPhotoPermission =>
      'Elige tu única foto de perfil Histae. Solo se revelará tras un acuerdo mutuo.';

  @override
  String get iosLocalNetworkPermission =>
      'Durante el desarrollo, Histae se conecta al servidor de prueba de tu red local.';

  @override
  String get profileAtYourPace => 'A su ritmo.';

  @override
  String get matchesEmptyTitle => 'Aún no hay encuentros';

  @override
  String get billingRestorePurchases => 'Restaurar mis compras';

  @override
  String get billingStorePriceUnavailable => 'Precio del store no disponible';

  @override
  String get billingStorePending =>
      'Compra pendiente de confirmación del store.';

  @override
  String get billingStorePurchaseFailed =>
      'No se puede confirmar la compra para esta cuenta.';

  @override
  String get billingStoreVerifying => 'Verificando la compra…';

  @override
  String get billingStoreGrace => 'Periodo de gracia del pago';

  @override
  String get billingStoreRevoked => 'Suscripción revocada';

  @override
  String get billingStoreOnHold =>
      'Suscripción suspendida por un problema de pago';

  @override
  String billingStorePricePerMonth(String price) {
    return '$price al mes';
  }

  @override
  String billingStorePricePerYear(String price) {
    return '$price al año';
  }

  @override
  String get billingStoreContinue => 'Continuar en el store';

  @override
  String billingStoreConfirm(String price) {
    return 'Suscripción con renovación automática y sin prueba gratuita: $price. El store confirmará el importe antes del pago.';
  }

  @override
  String get billingStorePriceInSubscription =>
      'El precio de esta oferta aparece en Mi suscripción.';

  @override
  String get billingStoreDeletionNotice =>
      'Eliminar tu cuenta de Histae no cancela una suscripción de App Store o Google Play. Gestiona o cancela la suscripción en su tienda antes de eliminar la cuenta.';

  @override
  String get accountIdentifierTitle => 'Identificador de mi cuenta';

  @override
  String get accountIdentifierCopy => 'Copiar mi identificador';

  @override
  String get accountIdentifierCopied => 'Identificador copiado';

  @override
  String get accountIdentifierCopyFailed =>
      'No se ha podido copiar el identificador';

  @override
  String get subscriptionPreviousOffer => 'Oferta anterior';

  @override
  String get subscriptionNextOffer => 'Siguiente oferta';

  @override
  String subscriptionOfferPosition(int current, int total) {
    return 'Oferta $current de $total';
  }

  @override
  String get subscriptionFreeOffer => 'Gratis';

  @override
  String get subscriptionMonthlyOffer => 'Mensual';

  @override
  String get subscriptionAnnualOffer => 'Anual';

  @override
  String get registrationProfileStep => 'Tu perfil';

  @override
  String get registrationSexLabel => 'Sexo (obligatorio)';

  @override
  String get registrationPreferencesStep => 'Tus preferencias';

  @override
  String get registrationConsentsStep => 'Tus consentimientos';

  @override
  String get registrationPhoneStep => 'Tu número';

  @override
  String registrationStep(int step, String title) {
    return 'Paso $step de 4 · $title';
  }

  @override
  String get registrationContinue => 'Continuar';

  @override
  String get registrationLocalDraft =>
      'Tómate tu tiempo para presentarte. Tus datos permanecen en este dispositivo durante el registro y solo se enviarán después de verificar tu número.';

  @override
  String get registrationSensitiveDraft =>
      'Tu sexo y tus preferencias solo se enviarán con tu consentimiento en el siguiente paso, después de verificar tu número.';

  @override
  String get registrationConsentIntro =>
      'Para registrarte debes aceptar las condiciones y leer el aviso de privacidad. Los datos sensibles y la ubicación son opcionales y revocables por separado. Para descubrir perfiles se necesitan ambos.';

  @override
  String get identityReactivation =>
      'Para volver a indicar este dato tras borrarlo, contacta con soporte en Ajustes.';

  @override
  String get initialSexWarning =>
      'Esta decisión es definitiva. Solo soporte podrá corregirla.';

  @override
  String get initialSexSave => 'Confirmar decisión definitiva';

  @override
  String get withdrawalSaved =>
      'Retirada registrada. Actualiza tus opciones para comprobar los demás permisos.';

  @override
  String get registrationSensitiveConsent =>
      'Acepto que Histae use mi sexo y mis preferencias para sugerirme perfiles';

  @override
  String get registrationLocationConsent =>
      'Acepto que Histae use mi ubicación para sugerirme perfiles';

  @override
  String get registrationPhoneTitle => 'Un último paso y ya estás aquí.';

  @override
  String get registrationPhoneIntro =>
      'Verifica tu número por SMS para crear tu cuenta y guardar tu presentación. Tu número no aparecerá en tu perfil.';

  @override
  String get registrationLeaveTitle => '¿Salir del registro?';

  @override
  String get registrationLeaveBody =>
      'Se perderá la información de este registro que no se haya guardado.';

  @override
  String get registrationExistingAccount =>
      'Este número ya está vinculado a una cuenta de Histae. Accede a tu espacio: se conservará tu perfil actual.';

  @override
  String get registrationSaving => 'Finalizar tu registro';

  @override
  String get registrationRetrySave =>
      'Tu número está verificado. Tus datos se conservan durante el registro: puedes volver a guardarlos sin pedir otro código.';

  @override
  String get registrationChooseDate => 'Elegir una fecha';

  @override
  String get registrationAdultOnly => 'Debes tener al menos 18 años.';

  @override
  String registrationAgeValue(int value) {
    return '$value años';
  }

  @override
  String registrationDistanceValue(int value) {
    return '$value km';
  }

  @override
  String registrationDecrease(String label) {
    return 'Disminuir: $label';
  }

  @override
  String registrationIncrease(String label) {
    return 'Aumentar: $label';
  }

  @override
  String get phoneCountry => 'País';

  @override
  String get phoneCountryFrance => 'Francia (+33)';

  @override
  String get phoneNationalLabel => 'Número de teléfono';

  @override
  String get phoneNationalHint => '06 12 34 56 78';

  @override
  String get phoneNationalHelp =>
      'El prefijo +33 se añade automáticamente. Puedes incluir el 0 inicial.';

  @override
  String otpResendIn(int seconds) {
    return 'Pide otro código en $seconds s';
  }

  @override
  String otpPhoneInUse(String phone) {
    return 'Número utilizado: $phone';
  }

  @override
  String get otpSendUnconfirmed =>
      'No hemos podido confirmar la solicitud. Vuelve a intentarlo antes de introducir el código recibido.';

  @override
  String feedReadingCountdown(int seconds) {
    String _temp0 = intl.Intl.pluralLogic(
      seconds,
      locale: localeName,
      other: '$seconds segundos más para conocer este perfil',
      one: '1 segundo más para conocer este perfil',
    );
    return '$_temp0';
  }

  @override
  String get feedReadingProgress => 'Tiempo para conocer el perfil';

  @override
  String get feedReadingReady =>
      'Ya puedes indicar que te gusta este perfil o pasar al siguiente.';

  @override
  String get screenPrivacyLabel => 'Contenido protegido';

  @override
  String get screenCaptureHelp =>
      'Detén la grabación o el uso compartido de pantalla para volver a Histae.';

  @override
  String get discoveryPhotoBody =>
      'Añade una foto para acceder al feed. Será privada: solo tus encuentros podrán verla después de que ambos aceptéis revelar vuestras fotos.';

  @override
  String get discoveryTraitsBody =>
      'Elige al menos un rasgo que te describa para acceder al feed.';

  @override
  String get discoveryBiographyBody =>
      'Añade una presentación para acceder al feed.';

  @override
  String get discoveryAnswersBody =>
      'Guarda al menos una respuesta para acceder al feed.';

  @override
  String get photoRevealTitle => 'Un rostro detrás de las palabras.';

  @override
  String get photoRevealBody =>
      'Cuando ambos queráis, descubrid vuestras fotos. Esta decisión solo se aplica a este match y puedes retirarla en cualquier momento.';

  @override
  String get photoRevealShare => 'Revelar nuestras fotos';

  @override
  String get photoRevealManage => 'Nuestras fotos';

  @override
  String get photoRevealWaitingAction => 'Foto: ya has aceptado';

  @override
  String get photoRevealWaiting =>
      'Ya has aceptado. Vuestras fotos seguirán siendo privadas hasta que la otra persona haga lo mismo.';

  @override
  String get photoRevealShared => 'Los dos habéis elegido veros.';

  @override
  String get photoRevealWithdraw => 'Retirar mi consentimiento';

  @override
  String get photoRevealWithdrawTitle => '¿Ocultar vuestras fotos?';

  @override
  String get photoRevealWithdrawBody =>
      'Tu foto se ocultará a esta persona y dejarás de ver la suya, también en la conversación y la lista de matches. Los mensajes se conservarán.';

  @override
  String get photoRevealWithdrawalPending =>
      'La retirada aún no está confirmada. Las fotos están ocultas en este dispositivo; inténtalo de nuevo para confirmarla con el servidor.';

  @override
  String get photoRevealRetryWithdrawal => 'Confirmar la retirada';

  @override
  String get photoRevealWithdrawn =>
      'Has retirado tu consentimiento. Ambas fotos están ocultas.';

  @override
  String get photoRevealMissing =>
      'Ambos debéis tener una foto disponible para revelar vuestras fotos. Gestiona la tuya desde tu perfil.';

  @override
  String get chatPageRead => 'Leído';

  @override
  String matchesStringsFirstPeriodEndsOn(Object arg0) {
    return 'Fin del primer período el $arg0';
  }

  @override
  String get messageShowDate => 'Mostrar la fecha del mensaje';

  @override
  String get photoPageTakeAPhoto => 'Hacer una foto';

  @override
  String get profilePhotoProcessingUnavailable =>
      'No se puede preparar la foto en este momento. Inténtalo de nuevo dentro de un instante.';

  @override
  String get iosCameraPermission =>
      'Histae utiliza la cámara para hacer tu foto de perfil. Será privada hasta que ambos aceptéis revelarla en cada encuentro.';

  @override
  String get privacyRightAccessHelp =>
      'Solicitar qué datos tiene Histae sobre ti y cómo se utilizan. Para descargar un archivo, abre «Exportar mis datos».';

  @override
  String get privacyRightErasureHelp =>
      'Solicitar a Histae la eliminación de tu cuenta y sus datos. Cuando se aprueba la solicitud, se inicia la eliminación de la cuenta. Para iniciarla directamente, utiliza «Eliminar mi cuenta».';

  @override
  String get privacyRightPortabilityHelp =>
      'Solicitar un archivo reutilizable con determinados datos que has facilitado a Histae, para conservarlos o enviarlos a otro servicio.';

  @override
  String get privacyRightRectificationHelp =>
      'Solicitar la corrección de información inexacta o incompleta que no puedes modificar en la app. Puedes cambiar tu presentación, respuestas y preferencias directamente en «Mi perfil».';

  @override
  String get privacyRightRestrictionHelp =>
      'Solicitar la suspensión temporal de determinados usos de tus datos, por ejemplo mientras se comprueba información que has impugnado. Los datos pueden seguir conservándose.';

  @override
  String get privacyRightObjectionHelp =>
      'Solicitar que cese un uso concreto de tus datos, según tu situación y el tratamiento correspondiente. Para retirar un consentimiento, abre «Mis consentimientos».';

  @override
  String get privacyRightExplanationTitle => '¿Para qué sirve esta solicitud?';

  @override
  String get privacyRequestDetailsLabel => 'Detalla tu solicitud';

  @override
  String get privacyRequestRectificationPrompt =>
      'Indica el dato que quieres corregir y el cambio que solicitas.';

  @override
  String get privacyRequestDetailsInvalid =>
      'Detalla tu solicitud en un máximo de 1000 caracteres.';

  @override
  String get privacyRequestYourMessage => 'Tu mensaje';

  @override
  String get privacyRequestTeamResponse => 'Respuesta del equipo';

  @override
  String consentDocumentDate(String date) {
    return 'Documento del $date';
  }

  @override
  String get consentDocumentDatePending =>
      'Fecha del documento en proceso de validación.';

  @override
  String get creditRecoveryFreeTitle => 'Has agotado tus créditos gratuitos';

  @override
  String get creditRecoveryWatchDescription =>
      'Un vídeo opcional te permite ganar un crédito para continuar.';

  @override
  String get creditRecoveryWeeklyTitle => 'Has alcanzado tu límite semanal';

  @override
  String get creditRecoveryWeeklyLimit =>
      'Has alcanzado tu límite semanal. Se renueva el lunes a las 00:00 UTC. Con Premium, las continuaciones son ilimitadas.';

  @override
  String get creditRecoveryViewSubscriptions => 'Descubrir las suscripciones';

  @override
  String get draftsAutosave =>
      'El borrador se guarda automáticamente en este dispositivo.';

  @override
  String get draftsKeptOnDevice =>
      'Tu borrador permanecerá en este dispositivo. Tus respuestas no se publicarán.';

  @override
  String get draftsStorageFailed =>
      'No se puede guardar el borrador en este dispositivo ahora. Mantén esta pantalla abierta para conservar tu texto.';

  @override
  String get draftsDiscardTitle => '¿Eliminar este borrador?';

  @override
  String get draftsDiscardBody =>
      'El formulario volverá a tus respuestas guardadas. Tus respuestas publicadas no cambiarán.';

  @override
  String get draftsDiscard => 'Eliminar el borrador';

  @override
  String get feedGuideTitle => 'Encuentra tu ritmo';

  @override
  String get feedGuideIntro =>
      'Algunas indicaciones para descubrir los perfiles a tu ritmo.';

  @override
  String get feedGuideReadTitle => 'Tres segundos para empezar';

  @override
  String get feedGuideReadBody =>
      'Deja que se llene la barra de arriba. Después podrás indicar que te gusta el perfil o pasar al siguiente.';

  @override
  String get feedGuideLikeTitle => 'Dos toques para dar un me gusta';

  @override
  String get feedGuideLikeBody =>
      'Toca dos veces el perfil para enviar un me gusta. También puedes usar el botón del corazón.';

  @override
  String get feedGuidePassTitle => 'Lee y después pasa';

  @override
  String get feedGuidePassBody =>
      'Desplázate hasta el final del perfil y desliza hacia arriba para pasar. El botón Pasar hace lo mismo.';

  @override
  String get feedGuideTabsTitle => 'Cambia de sección';

  @override
  String get feedGuideTabsBody =>
      'Desliza horizontalmente entre Perfil, Feed y Matches, o usa los botones de la parte inferior.';

  @override
  String get feedGuideDone => 'Entendido';

  @override
  String get helpTitle => 'Ayuda y contacto';

  @override
  String get supportNewRequest => 'Nueva solicitud';

  @override
  String get supportRequestHistory => 'Tus solicitudes';

  @override
  String get supportNoRequests => 'Todavía no has enviado ninguna solicitud.';

  @override
  String get caseworkReports => 'Mis reportes';

  @override
  String get caseworkSupport => 'Asistencia';

  @override
  String get caseworkReceipt => 'Seguimiento de la supresión';

  @override
  String get caseworkThread => 'Conversación';

  @override
  String get caseworkUnavailable =>
      'No se encuentra la solicitud o ha caducado.';

  @override
  String get caseworkReceiptHelp =>
      'Obtén un código de seguimiento antes de cerrar tu cuenta. Es válido durante 90 días. Un código nuevo sustituye al anterior.';

  @override
  String get caseworkGenerate => 'Obtener un código de seguimiento';

  @override
  String get caseworkGenerateNewReceipt => 'Generar un código nuevo';

  @override
  String get caseworkReceiptUnconfirmed =>
      'No se ha podido confirmar que se haya creado el código. Si se creó uno, el nuevo lo sustituirá.';

  @override
  String get caseworkSupportHelp =>
      'Describe tu solicitud y vuelve a esta pantalla para leer la respuesta.';

  @override
  String get caseworkSaveCode => 'Guarda este código en un lugar seguro.';

  @override
  String get caseworkCopy => 'Copiar código';

  @override
  String get caseworkRefresh => 'Actualizar';

  @override
  String get caseworkEmpty => 'No hay elementos que mostrar.';

  @override
  String get caseworkMore => 'Mostrar más';

  @override
  String get caseworkAssistedExport => 'Descargar la exportación asistida';

  @override
  String get caseworkMessage => 'Tu mensaje';

  @override
  String get caseworkLimit => 'Máximo de 1000 caracteres.';

  @override
  String get caseworkMessageLimitReached =>
      'Has alcanzado el límite del mensaje.';

  @override
  String get caseworkSend => 'Enviar';

  @override
  String get caseworkWriteUnconfirmed =>
      'No se ha podido confirmar el envío. Actualiza el historial para comprobar si aparece tu mensaje.';

  @override
  String get caseworkWriteReviewed =>
      'Comprueba si tu mensaje aparece en el historial antes de retomar el borrador.';

  @override
  String get caseworkResumeDraft => 'Retomar el borrador';

  @override
  String get caseworkDiscardDraft => 'Descartar el borrador';

  @override
  String get logoutAllConfirmed => 'Se han cerrado todas tus sesiones.';

  @override
  String get logoutAllRefused =>
      'Se ha cerrado la sesión en este dispositivo. Histae ha rechazado la solicitud de cerrar todas las sesiones.';

  @override
  String get logoutAllUnconfirmed =>
      'Se ha cerrado la sesión en este dispositivo. Queda por confirmar si se han cerrado las demás sesiones.';

  @override
  String get caseworkCategory => 'Tema de la solicitud';

  @override
  String get caseworkYou => 'Tú';

  @override
  String get caseworkTeam => 'Equipo de Histae';

  @override
  String get caseworkLogin => 'Inicio de sesión';

  @override
  String get caseworkBilling => 'Pagos';

  @override
  String get caseworkAppeal => 'Recurso';

  @override
  String get caseworkPrivacy => 'Datos personales';

  @override
  String get caseworkOther => 'Otro';

  @override
  String get caseworkPending => 'Pendiente';

  @override
  String get caseworkClosed => 'Cerrado';

  @override
  String get caseworkInProgress => 'En curso';

  @override
  String get caseworkCompleted => 'Completado';

  @override
  String get caseworkInappropriateContent => 'Contenido inapropiado';

  @override
  String get caseworkFakeProfile => 'Perfil falso';

  @override
  String get caseworkHarassment => 'Acoso';

  @override
  String get caseworkSpam => 'Spam';

  @override
  String get helpIntro =>
      '¿Tienes alguna pregunta sobre Histae? Aquí encontrarás indicaciones útiles.';

  @override
  String get helpReviewGuide => 'Volver a ver la guía del feed';

  @override
  String get helpFeedQuestion => '¿Por qué está vacío mi feed?';

  @override
  String get helpFeedAnswer =>
      'Comprueba los pasos del feed, como tu perfil, tu foto, tus preferencias y tu ubicación. Si todo está listo, puede que ahora mismo no haya perfiles compatibles. Puedes ajustar tus preferencias o actualizar el feed.';

  @override
  String get helpPhotoQuestion => '¿Quién puede ver mi foto?';

  @override
  String get helpPhotoAnswer =>
      'Tu foto es necesaria para acceder al feed, donde permanece oculta. En una conversación, solo se muestra cuando ambos aceptáis. Puedes retirar tu consentimiento en las opciones de la conversación.';

  @override
  String get helpCreditsQuestion => '¿Cómo funcionan los créditos?';

  @override
  String get helpCreditsAnswer =>
      'Los créditos gratuitos se renuevan el lunes a las 00:00 UTC. Un vídeo opcional permite ganar un crédito si tu saldo tiene espacio. Los créditos de vídeo no utilizados caducan al mismo tiempo. El límite semanal de continuaciones se aplica a todas las fuentes; Premium elimina ese límite. Consulta tus saldos y la próxima renovación en hora local en Tus créditos.';

  @override
  String get helpPurchasesQuestion => '¿Dónde gestiono mi suscripción?';

  @override
  String get helpPurchasesAnswer =>
      'Abre Mi suscripción desde tu perfil. Las compras móviles se realizan en la tienda del teléfono. Las opciones de gestión y cancelación dependen del proveedor indicado en tu suscripción. Una suscripción comprada en el sitio web se gestiona en el sitio web.';

  @override
  String get helpRestoreQuestion => '¿Para qué sirve Restaurar compras?';

  @override
  String get helpRestoreAnswer =>
      'Este botón pide a la tienda que encuentre una compra existente, por ejemplo tras reinstalar la app. Usa la cuenta de la tienda y la cuenta Histae vinculadas a la compra. No crea una suscripción nueva.';

  @override
  String get helpDraftsQuestion => '¿Dónde están mis borradores?';

  @override
  String get helpDraftsAnswer =>
      'Las respuestas que estás preparando y los mensajes sin enviar permanecen cifrados en este dispositivo. Abre de nuevo el editor de respuestas o la conversación para recuperarlos. Las respuestas solo se publican cuando confirmas. Los borradores se eliminan al cerrar sesión y no se sincronizan entre dispositivos.';

  @override
  String get helpSafetyQuestion =>
      '¿Cómo denuncio un problema o protejo mi cuenta?';

  @override
  String get helpSafetyAnswer =>
      'Puedes denunciar o bloquear a una persona desde su perfil en el feed o las opciones de la conversación. En Privacidad y seguridad encontrarás tus consentimientos, sesiones y solicitudes sobre datos.';

  @override
  String get helpContactTitle => '¿Necesitas ayuda?';

  @override
  String get helpEmailComingSoon => 'Correo electrónico próximamente.';

  @override
  String get helpContactButton => 'Contactar por correo electrónico';

  @override
  String get helpEmailSubject => 'Ayuda Histae';

  @override
  String get helpEmailFailed =>
      'No se ha podido abrir tu aplicación de correo.';

  @override
  String get matchesSearchLabel => 'Buscar por nombre';

  @override
  String get matchesSearchClear => 'Borrar la búsqueda';

  @override
  String get matchesSearchEmpty =>
      'Ningún match cargado coincide con este nombre.';

  @override
  String get matchesSearchLoadedOnly =>
      'La búsqueda incluye los matches ya cargados. Puedes cargar más abajo.';

  @override
  String creditRenewalNext(String date) {
    return 'Próxima renovación: $date (hora local).';
  }

  @override
  String get readingButtonLabel => 'Aa';

  @override
  String get readingTitle => 'Comodidad de lectura';

  @override
  String get readingClose => 'Cerrar los ajustes de lectura';

  @override
  String get readingIntro =>
      'Ajusta el texto de las biografías y las respuestas. Tus preferencias se guardan en este dispositivo.';

  @override
  String get readingTextSize => 'Tamaño del texto';

  @override
  String get readingSizeStandard => 'Estándar';

  @override
  String get readingSizeComfortable => 'Cómodo';

  @override
  String get readingSizeLarge => 'Grande';

  @override
  String get readingLineSpacing => 'Espacio entre líneas';

  @override
  String get readingSpacingStandard => 'Normal';

  @override
  String get readingSpacingRelaxed => 'Amplio';

  @override
  String get readingSpacingSpacious => 'Muy amplio';

  @override
  String get readingPreview => 'Vista previa';

  @override
  String get readingPreviewText =>
      'Una librería donde pasar horas, un café que se alarga y un paseo sin rumbo. ¿Cómo sería tu domingo ideal?';

  @override
  String get readingSystemScale =>
      'Se sigue respetando el tamaño de texto elegido en los ajustes del teléfono.';

  @override
  String get readingReset => 'Restablecer los ajustes predeterminados';

  @override
  String get readingSaveFailed =>
      'Esta opción se aplica durante esta sesión, pero no se ha podido guardar. Vuelve a seleccionarla para intentarlo de nuevo.';

  @override
  String get matchesArchivedTitle => 'Archivadas';

  @override
  String get matchesInactivityPolicy =>
      'Tras 10 días sin un nuevo mensaje, la conversación confirmada se archiva. Se avisa a los 23 días; el match y los mensajes se eliminan a los 30 días. Un nuevo mensaje reinicia el plazo sin gastar otro crédito.';

  @override
  String matchesInactivityDeadline(String date) {
    return 'Sin un nuevo mensaje, esta conversación se eliminará el $date. Retomarla no consume créditos.';
  }

  @override
  String get matchesInactivityInfo => 'Archivo y eliminación';

  @override
  String get matchesArchivesEmpty =>
      'Todavía no hay conversaciones archivadas.';

  @override
  String get helpChildSafetyQuestion =>
      '¿Un menor o una posible situación de explotación en Histae?';

  @override
  String get helpChildSafetyAnswer =>
      'Histae es para personas de 18 años o más. En el menú de un perfil o una conversación, elija la opción para denunciar a la persona, después “Otro motivo” y describa los hechos. También puede bloquearla o contactar con el soporte más abajo. No envíe imágenes o vídeos explícitos ni reenvíe esos contenidos. En caso de peligro inmediato, contacte con emergencias sin esperar al soporte.';

  @override
  String get helpChildSafetyStandards =>
      'Consulte nuestras normas de seguridad infantil.';

  @override
  String get helpLinkFailed =>
      'No se ha podido abrir el enlace. Inténtelo desde el sitio web de Histae.';

  @override
  String get reportChildSafetyHint =>
      '¿Sospecha que es menor o existe riesgo de explotación? Elija “Otro motivo” y describa los hechos. No copie contenido sexual explícito ni intente recopilar copias.';

  @override
  String get chatPageMessageLimitReached =>
      'Has alcanzado el límite de 500 caracteres.';

  @override
  String get storeUpdateTitle => 'Hay una actualización disponible.';

  @override
  String get storeUpdateBody =>
      'Hay una nueva versión de Histae. Actualiza la aplicación para continuar.';

  @override
  String get storeUpdateOpen => 'Abrir la tienda';

  @override
  String get storeUpdateOpenFailed =>
      'No se ha podido abrir la tienda. Inténtalo de nuevo en un momento.';

  @override
  String get notificationPreferencesTitle => 'Mis notificaciones';

  @override
  String get notificationPreferencesDescription =>
      'Estas opciones se aplican a tu cuenta en todos tus dispositivos. Los mensajes y los contadores de la app siguen disponibles.';

  @override
  String get notificationMessages => 'Mensajes';

  @override
  String get notificationMessagesDescription => 'Tienes un nuevo mensaje.';

  @override
  String get notificationNewMatches => 'Nuevos matches';

  @override
  String get notificationNewMatchesDescription => 'Ambos queréis conoceros.';

  @override
  String get notificationContinuations => 'Continuaciones';

  @override
  String get notificationContinuationsDescription =>
      'Una invitación a continuar o la confirmación de que ambos habéis aceptado.';

  @override
  String get notificationPhotos => 'Fotos compartidas';

  @override
  String get notificationPhotosDescription => 'Ya podéis ver vuestras fotos.';

  @override
  String get notificationReminders => 'Recordatorios de plazos';

  @override
  String get notificationRemindersDescription =>
      'El fin del primer periodo o la próxima eliminación de una conversación inactiva.';

  @override
  String get notificationAccountSecurity => 'Cuenta y seguridad';

  @override
  String get notificationAccountSecurityDescription =>
      'Nuevos accesos, novedades de asistencia o de solicitudes de datos y problemas de pago.';

  @override
  String get notificationDiscreet => 'Notificaciones discretas';

  @override
  String get notificationDiscreetDescription =>
      'Ocultar los nombres en todas las notificaciones, también en la pantalla de bloqueo.';

  @override
  String get notificationSystemSettings => 'Ajustes del teléfono';

  @override
  String get notificationSystemSettingsDescription =>
      'Los ajustes del teléfono tienen prioridad. En Android también puedes elegir el sonido y la vibración por categoría.';

  @override
  String get notificationSystemSettingsFailed =>
      'Abre los ajustes del teléfono y luego las notificaciones de Histae.';

  @override
  String get notificationSettingsLoading =>
      'Cargando los ajustes de notificaciones';

  @override
  String get notificationSettingsUnavailable =>
      'Estos ajustes aún no están disponibles. Tus opciones actuales no cambian.';

  @override
  String get notificationSettingsUnconfirmed =>
      'No hemos podido confirmar el cambio o cargar los ajustes. Comprueba la opción que aparece antes de volver a intentarlo.';

  @override
  String get notificationSettingsRetry => 'Reintentar';

  @override
  String get notificationSettingsClose => 'Cerrar';

  @override
  String get notificationConversationTitle =>
      'Notificaciones de esta conversación';

  @override
  String get notificationConversationDescription =>
      'Silencia esta conversación en todos tus dispositivos. Los mensajes y su contador siguen disponibles. No se avisa a la otra persona.';

  @override
  String get notificationConversationActive =>
      'Esta conversación no está silenciada. Tus preferencias por categoría siguen aplicándose.';

  @override
  String get notificationMutedIndefinitely =>
      'Notificaciones silenciadas hasta que las reactives.';

  @override
  String notificationMutedUntil(String date) {
    return 'Notificaciones silenciadas hasta el $date.';
  }

  @override
  String get notificationUnmute => 'Reactivar las alertas';

  @override
  String get notificationMuteHour => 'Silenciar durante una hora';

  @override
  String get notificationMuteTomorrow => 'Silenciar hasta mañana';

  @override
  String get notificationMuteIndefinitely => 'Silenciar hasta que las reactive';

  @override
  String get photoCropTitle => 'Ajustar mi foto';

  @override
  String get photoCropInstructions =>
      'Mueve la foto o pellizca para ajustar el zoom. Revisa también el avatar.';

  @override
  String get photoCropAvatar => 'Avatar en tus conversaciones';

  @override
  String get photoCropZoom => 'Zoom';

  @override
  String photoCropZoomPercent(int percent) {
    return '$percent %';
  }

  @override
  String get photoCropRotate => 'Girar la foto';

  @override
  String get photoCropReset => 'Restablecer el encuadre';

  @override
  String get photoCropZoomOut => 'Alejar';

  @override
  String get photoCropZoomIn => 'Acercar';

  @override
  String get photoCropUse => 'Usar este encuadre';

  @override
  String get photoCropPreparing => 'Preparando la foto…';

  @override
  String get photoCropBack => 'Volver a elegir la foto';

  @override
  String get photoCropSelectionReady => 'Tu nueva foto aún no se ha guardado.';

  @override
  String get photoCropSavePhoto => 'Guardar mi foto';

  @override
  String get photoCropResumeUpload => 'Reanudar el envío';

  @override
  String get devicesPageTokenConflict =>
      'Este dispositivo sigue asociado a otra cuenta. Vuelve a intentarlo o elimínalo de esa cuenta.';

  @override
  String get devicesPageDeviceLimit =>
      'Tu cuenta ya tiene tres dispositivos registrados. Elimina uno de la lista y vuelve a intentarlo.';

  @override
  String get devicesPageReceiveAlerts => 'Recibir notificaciones';

  @override
  String get discoveryIdentityCorrectionNeeded =>
      'Este campo está bloqueado. Solicita una corrección en tus ajustes de privacidad.';

  @override
  String get discoveryInitialSexNeeded =>
      'Indica tu sexo para descubrir perfiles. Tendrás que confirmar esta elección definitiva.';

  @override
  String get discoveryEnterSex => 'Indicar mi sexo';

  @override
  String get discoveryRequestIdentityCorrection => 'Solicitar una corrección';

  @override
  String get biographyLimitReached =>
      'Has alcanzado el límite de la presentación.';

  @override
  String get matchesSyncUnavailable =>
      'La sincronización no está disponible temporalmente. Reconectando…';

  @override
  String get conversationAccessLost =>
      'Ya no tienes acceso a esta conversación.';

  @override
  String get consentConfirmTranslation => 'Confirmar esta traducción';

  @override
  String get consentResultUnknown =>
      'No hemos podido confirmar que se hayan guardado tus decisiones. Revísalas antes de volver a intentarlo.';

  @override
  String get blocksPageInvalid =>
      'La lista de perfiles bloqueados ha cambiado. Actualízala para continuar.';

  @override
  String get blocksPageFailed =>
      'No se han podido cargar más perfiles bloqueados.';
}
